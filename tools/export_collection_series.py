#!/usr/bin/env python3
"""Export the editable gallery series workbook against the existing 252-card SV8 pool.

The workbook's card_type values come from PokemonTCG/pokemon-tcg-data:
https://github.com/PokemonTCG/pokemon-tcg-data/blob/master/cards/en/sv8.json
Git blob e57086ffb443650333344e01d2bdada0143601ff. All 252 IDs, source
numbers, names, rarities and image URLs matched openpack_pool.json.
Use the sole Pokémon types value, or the Trainer/Energy supertype, in lowercase.

The initial workbook assigns cards sorted by raw rarity and numeric source number
to series 01–04 in one repeating cycle. Slots then follow source number within each
series. The workbook can be edited as long as it preserves the invariants below.
"""

from __future__ import annotations

import argparse
from collections import Counter
import json
from pathlib import Path, PurePosixPath
import re
import tempfile
import xml.etree.ElementTree as ET
from zipfile import BadZipFile, ZipFile


ROOT = Path(__file__).resolve().parents[1]
WORKBOOK = ROOT / "config_tables" / "collection_series.xlsx"
POOL = ROOT / "godot" / "data" / "packs" / "openpack_pool.json"
OUTPUT = ROOT / "godot" / "data" / "cards" / "collection_series.json"
SERIES_IDS = {f"series_{index:02d}": f"collection.series.{index:02d}" for index in range(1, 5)}
SLOTS_PER_SERIES = 63
CARD_TYPES = {
    "grass", "fire", "water", "lightning", "psychic", "fighting",
    "darkness", "metal", "dragon", "colorless", "trainer", "energy",
}
CARD_COLUMNS = ("card_id", "source_number", "name", "rarity", "card_type", "series_id", "series_number")
SHEET_NS = "{http://schemas.openxmlformats.org/spreadsheetml/2006/main}"
REL_ID = "{http://schemas.openxmlformats.org/officeDocument/2006/relationships}id"


def read_xml(book: ZipFile, part: str) -> ET.Element:
    try:
        return ET.fromstring(book.read(part))
    except KeyError:
        raise ValueError(f"Workbook is missing {part}") from None


def rich_text(node: ET.Element) -> str:
    text_nodes = node.findall(f"{SHEET_NS}t") + node.findall(f"{SHEET_NS}r/{SHEET_NS}t")
    return "".join(item.text or "" for item in text_nodes)


def cell_value(cell: ET.Element, shared_strings: list[str]) -> str | int | None:
    address = cell.attrib["r"]
    if cell.find(f"{SHEET_NS}f") is not None:
        raise ValueError(f"Formula in {address}. Enter a literal value.")
    kind = cell.get("t", "n")
    if kind == "inlineStr":
        value = cell.find(f"{SHEET_NS}is")
        return rich_text(value) if value is not None else None
    raw = cell.findtext(f"{SHEET_NS}v")
    if not raw:
        return None
    if kind == "s":
        return shared_strings[int(raw)]
    if kind == "str":
        return raw
    if kind == "n" and re.fullmatch(r"[0-9]+", raw):
        return int(raw)
    raise ValueError(f"Expected a text or whole-number cell at {address}.")


def read_sheet(book: ZipFile, sheet_name: str, columns: tuple[str, ...]) -> list[dict]:
    workbook = read_xml(book, "xl/workbook.xml")
    sheet = workbook.find(f".//{SHEET_NS}sheet[@name='{sheet_name}']")
    if sheet is None:
        raise ValueError(f"Workbook is missing the {sheet_name!r} worksheet.")
    relations = read_xml(book, "xl/_rels/workbook.xml.rels")
    target = next((item.attrib["Target"] for item in relations if item.get("Id") == sheet.attrib[REL_ID]), None)
    if target is None:
        raise ValueError(f"Workbook has no worksheet file for {sheet_name!r}.")
    part = target.lstrip("/") if target.startswith("/") else str(PurePosixPath("xl", target))
    shared = []
    if "xl/sharedStrings.xml" in book.namelist():
        shared = [rich_text(item) for item in read_xml(book, "xl/sharedStrings.xml")]
    worksheet = read_xml(book, part)
    values_by_row = []
    for row in worksheet.findall(f"{SHEET_NS}sheetData/{SHEET_NS}row"):
        values = [None] * len(columns)
        for cell in row:
            value = cell_value(cell, shared)
            if value is None or value == "":
                continue
            address = cell.attrib["r"]
            column = address.rstrip("0123456789")
            if len(column) != 1 or not "A" <= column < chr(ord("A") + len(columns)):
                raise ValueError(f"Unexpected populated cell {sheet_name}!{address}.")
            values[ord(column) - ord("A")] = value
        if any(value is not None for value in values):
            values_by_row.append(values)
    if not values_by_row or tuple(values_by_row[0]) != columns:
        raise ValueError(f"Expected {sheet_name} headers: {', '.join(columns)}.")
    return [dict(zip(columns, row)) for row in values_by_row[1:]]


def load_pool(path: Path) -> dict:
    source = json.loads(path.read_text(encoding="utf-8-sig"))
    if not isinstance(source, list) or len(source) != SLOTS_PER_SERIES * len(SERIES_IDS):
        raise ValueError("Expected 252 cards in the SV8 pool.")
    cards = {}
    for row in source:
        card_id = row["id"]
        number = row["number"]
        if (row["setId"] != "sv8" or not re.fullmatch(r"[1-9][0-9]*", number)
                or card_id != f"sv8-{number}" or card_id in cards or not row["rarity"]):
            raise ValueError(f"Invalid or duplicate card in the SV8 pool: {card_id}.")
        cards[card_id] = row
    expected = {f"sv8-{index}" for index in range(1, len(source) + 1)}
    if cards.keys() != expected:
        raise ValueError("The SV8 pool IDs must cover sv8-1 through sv8-252.")
    return cards


def export_progress(book: ZipFile) -> dict:
    rows = read_sheet(book, "progress", ("track", "target", "priority", "reward_key", "template_id"))
    targets = {"row": {5}, "rarity": {0}, "series": {15, 30, 45}, "total": {50, 100}, "complete": {SLOTS_PER_SERIES}}
    groups = {track: {} for track in targets}
    priorities = set()
    for row in rows:
        track, target = row["track"], row["target"]
        priority, reward, template = row["priority"], row["reward_key"], row["template_id"] or ""
        if track not in targets or type(target) is not int or target not in targets[track] or target in groups[track]:
            raise ValueError(f"Invalid or duplicate collection milestone: {track!r} {target!r}.")
        if type(priority) is not int or priority <= 0 or priority in priorities:
            raise ValueError(f"Expected positive, distinct priorities in progress: {track} {target}.")
        if not isinstance(reward, str) or not re.fullmatch(r"collection\.progress\.reward\.[a-z0-9_]+", reward):
            raise ValueError(f"Invalid reward key in progress: {reward!r}.")
        if not isinstance(template, str) or (template and not re.fullmatch(r"(?:album|board)_[a-z0-9_{}]+", template)):
            raise ValueError(f"Invalid showcase template in progress: {template!r}.")
        priorities.add(priority)
        groups[track][target] = {"target": target, "reward_key": reward, "template_id": template, "priority": priority}
    if any(groups[track].keys() != expected for track, expected in targets.items()):
        raise ValueError("Collection progress is missing a required target.")
    return {
        "version": 1,
        "row": groups["row"][5],
        "rarity": groups["rarity"][0],
        "total": [groups["total"][target] for target in sorted(groups["total"])],
        "series": [groups["series"][target] for target in sorted(groups["series"])],
        "complete": groups["complete"][SLOTS_PER_SERIES],
    }


def export_data(workbook: Path, pool_path: Path) -> dict:
    pool = load_pool(pool_path)
    with ZipFile(workbook) as book:
        series_rows = read_sheet(book, "series", ("id", "title_key"))
        rows = read_sheet(book, "cards", CARD_COLUMNS)
        progress = export_progress(book)
    titles = {row["id"]: row["title_key"] for row in series_rows}
    if len(series_rows) != len(SERIES_IDS) or titles != SERIES_IDS:
        raise ValueError("Expected each series_01–series_04 ID and its matching localization key once.")
    cards = {}
    slots = {series_id: {} for series_id in SERIES_IDS}
    rarities = {series_id: Counter() for series_id in SERIES_IDS}
    for row in rows:
        card_id = row["card_id"]
        source = pool.get(card_id)
        if source is None or card_id in cards:
            raise ValueError(f"Unknown or duplicate workbook card ID: {card_id!r}.")
        source_number = int(source["number"])
        if (row["source_number"] != source_number or row["name"] != source["name"]
                or row["rarity"] != source["rarity"]):
            raise ValueError(f"Original number, name, or rarity differs from the pool for {card_id}.")
        card_type = row["card_type"]
        if card_type not in CARD_TYPES:
            raise ValueError(f"Missing or invalid card_type for {card_id}: {card_type!r}.")
        series_id, number = row["series_id"], row["series_number"]
        if series_id not in SERIES_IDS or type(number) is not int or not 1 <= number <= SLOTS_PER_SERIES:
            raise ValueError(f"Invalid series or slot for {card_id}: {series_id!r} {number!r}.")
        if number in slots[series_id]:
            raise ValueError(f"Duplicate slot {number:03d} in {series_id}.")
        slots[series_id][number] = source_number
        rarities[series_id][source["rarity"]] += 1
        cards[card_id] = {"series_id": series_id, "series_number": number, "card_type": card_type}

    missing = sorted(pool.keys() - cards.keys(), key=lambda card_id: int(pool[card_id]["number"]))
    if missing:
        raise ValueError(f"Missing pool IDs in cards: {', '.join(missing)}.")
    expected_slots = set(range(1, SLOTS_PER_SERIES + 1))
    for series_id, numbers in slots.items():
        if numbers.keys() != expected_slots:
            raise ValueError(f"{series_id} must have every slot 001–063.")
        ordered = [numbers[number] for number in range(1, SLOTS_PER_SERIES + 1)]
        if ordered != sorted(ordered):
            raise ValueError(f"{series_id} slots must follow the original numeric card order.")
    for rarity in sorted({card["rarity"] for card in pool.values()}):
        counts = [counts_per_series[rarity] for counts_per_series in rarities.values()]
        if max(counts) - min(counts) > 1:
            raise ValueError(f"{rarity} differs by more than one card across series: {counts}.")

    return {
        "series": [{"id": series_id, "title_key": title} for series_id, title in SERIES_IDS.items()],
        "cards": {card_id: cards[card_id] for card_id in sorted(cards, key=lambda key: int(pool[key]["number"]))},
        "progress": progress,
    }


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--check", action="store_true", help="Validate inputs and check the saved JSON without writing.")
    args = parser.parse_args()
    try:
        data = export_data(WORKBOOK, POOL)
        expected = (json.dumps(data, indent=2, ensure_ascii=False) + "\n").encode("utf-8")
        if args.check:
            if not OUTPUT.is_file() or OUTPUT.read_bytes() != expected:
                raise ValueError(f"{OUTPUT.relative_to(ROOT)} is stale or missing. Run the exporter without --check.")
            print("Collection series verified: 252 cards, four series of 63, rarity spread at most 1.")
        else:
            temporary = None
            try:
                with tempfile.NamedTemporaryFile(dir=OUTPUT.parent, delete=False) as temp:
                    temporary = Path(temp.name)
                    temp.write(expected)
                temporary.replace(OUTPUT)
            finally:
                if temporary is not None:
                    temporary.unlink(missing_ok=True)
            print(f"Exported {len(data['cards'])} cards to {OUTPUT.relative_to(ROOT)}.")
    except (BadZipFile, ET.ParseError, KeyError, TypeError, ValueError, IndexError, OSError) as error:
        parser.exit(1, f"Collection series export failed: {error}\n")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
