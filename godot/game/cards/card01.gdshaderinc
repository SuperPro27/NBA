#include "res://game/cards/card01_hair.gdshaderinc"
#include "res://game/cards/card01_arms.gdshaderinc"

uniform int cinema_part = 0;
uniform float window_film = 1.0;
uniform sampler2D window_matte : filter_linear, repeat_disable;
uniform sampler2D arm_underpaint : source_color, filter_linear, repeat_disable;
uniform sampler2D smile_art : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D jewel_fill : source_color, filter_linear, repeat_disable;
uniform sampler2D opening_matte : filter_linear, repeat_disable;
const int ROOM=1, DRAPES=2, PEOPLE=3, OUTFIT=4, CINEMA_SMILE=5, ARMS=6, HAIR=7;
const int FRAME=8, GLASS=9, EARRINGS=10, COUNTER=11, ROSE=12, FORELOCK=13;
const vec2 SIZE01=vec2(960.0,1200.0);
// Keep the hanging rail and rounded sill clear of the printed name and stats.
const float FIT01=0.835;
const vec2 CENTER01=vec2(480.0,582.0);

// Height and slopes in original artwork pixels.
vec3 dome01(vec2 p,vec2 radius,float height){
	vec2 q=p/radius;
	float d=max(0.0,1.0-dot(q,q));
	return height*vec3(d*d,-4.0*d*q/radius);
}

vec3 surface01(vec2 p){
	if(cinema_part==ROSE){
		return dome01(p-vec2(231,846),vec2(159,93),5.0)
			+dome01(p-vec2(166,849),vec2(91,74),22.0)
			+dome01(p-vec2(293,845),vec2(78,74),26.0);
	}
	if(cinema_part==OUTFIT){
		return dome01(p-vec2(608,911),vec2(133,106),5.0)
			+dome01(p-vec2(551,919),vec2(59,69),20.0)
			+dome01(p-vec2(667,911),vec2(79,85),26.0);
	}
	return dome01(p-vec2(611,892),vec2(128,153),10.0)
		+dome01(p-vec2(558,892),vec2(65,78),18.0)
		+dome01(p-vec2(659,885),vec2(79,96),24.0);
}

// Rail fixed, travelling folds and out-of-phase gusts on each side.
vec3 curtain_motion(vec2 p,float t){
	float side=sign(p.x-480.0);
	float d=side*(p.x-480.0);
	float drop=clamp((p.y-74.0)/970.0,0.0,1.0);
	float hang=drop*(1.55-0.55*drop);
	float phase=t*1.48-drop*4.1+side*1.3;
	float gust=0.65+0.29*sin(0.74*t+side*1.46)+0.12*sin(1.9*t-2.2*drop);
	float fold=d*0.185+0.68*sin(phase+0.04*d);
	float flow=gust*sin(phase)+0.32*sin(phase*1.63+d*0.025);
	return hang*vec3(-side*(23.0*flow+3.0*sin(fold)),1.8*flow*flow,6.0*sin(fold)+8.0*flow);
}

vec3 interior01(vec3 pos,vec2 uv,vec3 camera){
	vec2 p=uv*SIZE01;
	if(cinema_part==ARMS){return arm_vertex(pos,uv,camera);}
	if(cinema_part==FORELOCK){return forelock_vertex(pos,uv,fx_gradient_time);}
	if(cinema_part==EARRINGS){return pos;}
	float z=depth_placement.y;
	if(cinema_part==ROOM || cinema_part==DRAPES){
		z*=smoothstep(0.54,0.88,camera.z/length(camera));
		if(cinema_part==ROOM){
			pos.xy*=vec2(1.12,1.06);
		}else{
			vec3 offset=curtain_motion(p,fx_gradient_time);
			// Spread the two hems into the opening. Keep both outer edges behind the jambs.
			pos.x*=0.906;
			pos.x+=sign(480.0-p.x)*0.014*smoothstep(0.0,96.0,min(p.x,960.0-p.x));
			// Keep fabric behind the moving jamb even at the maximum tilt.
			pos.x+=sign(p.x-480.0)*0.081*(1.0-smoothstep(0.0,78.0,min(p.x,960.0-p.x)));
			pos.xy+=offset.xy/1200.0;
			z+=offset.z/1200.0;
		}
	}else if(cinema_part==HAIR){
		pos=hair_vertex(pos,uv,fx_gradient_time,1.0);
	}else if(cinema_part==PEOPLE || cinema_part==OUTFIT || cinema_part==ROSE){
		z+=surface01(p).x*smoothstep(0.55,0.9,camera.z/length(camera))/1200.0;
	}
	pos.xy*=1.0-0.72*z;
	pos.z+=z;
	return pos;
}

// The counter runs from the figures to just behind the metal lip.
// Leave a few pixels of overlap at the back to cover the ends of the cutouts.
float counter_back(float x){return 1049.0-0.011*x;}
const float CASE_BLEED=1.18;
vec3 cinema_vertex(vec3 pos,vec2 uv,vec3 camera){
	if(cinema_part==FRAME || cinema_part==GLASS || cinema_part==COUNTER){
		float z=clamp(depth_placement.y,-0.05,0.05)*smoothstep(0.56,0.84,normalize(camera).z);
		if(cinema_part==COUNTER){
			float x=mix(22.0,952.0,uv.x);
			vec2 src=vec2(x,counter_back(x)+uv.y*76.0);
			pos.xy=((src-SIZE01*0.5)*FIT01+CENTER01-SIZE01*0.5)*vec2(1,-1)/1200.0;
			z*=mix(0.18,1.64,uv.y);
		}else{
			pos.xy*=CASE_BLEED;
		}
		return vec3(pos.xy*(1.0-0.72*z),z);
	}
	pos=interior01(pos,uv,camera)*FIT01;
	pos.xy+=(CENTER01-0.5*SIZE01)*vec2(1,-1)/1200.0;
	return pos;
}

vec3 pearl01(float x){
	return 0.56+0.42*cos(x+vec3(0.0,2.094,4.189));
}
float bell01(float x){return exp(-x*x);}

vec3 restore01(vec3 base,vec2 uv){
	vec4 fill=texture(jewel_fill,uv);
	return mix(base,fill.rgb,fill.a);
}

vec4 earrings01(vec2 p,vec2 turn){
	bool gold=p.x<540.0;
	vec2 anchor=gold?vec2(399,466):vec2(699.5,545);
	vec2 d=p-anchor;
	if(abs(d.x)>57.0 || d.y< -22.0 || d.y>86.0){return vec4(0);}
	// The hook stays pinned; the shorter gold pendant oscillates faster.
	float t=fx_gradient_time;
	float phase=gold?t*3.68+0.34:t*2.94+2.16;
	float gust=0.82+0.18*sin(t*1.72);
	float swing=(gold?0.22:0.16)*gust*sin(phase)+0.034*sin(t*5.0+phase*0.19)-turn.x*0.13;
	float cs=cos(swing),sn=sin(swing);
	vec2 local=vec2(cs*d.x+sn*d.y,cs*d.y-sn*d.x);
	vec2 uv=(local+anchor)/SIZE01;
	float coverage=texture(window_matte,uv).a;
	vec3 metal=texture(paint,uv).rgb;
	vec3 tint=gold?vec3(1.0,0.69,0.18):vec3(0.47,0.83,1.0);
	float sweep=sin(phase+0.54)+turn.x*1.8+turn.y;
	float band=bell01((local.x+0.39*(local.y-32.0)-sweep*34.0)/6.4);
	metal+=tint*band*(0.06+1.1*metal.r);
	vec2 hot=gold?vec2(-5,24):vec2(17.5,54);
	vec2 q=local-hot;
	float pulse=pow(max(0.0,cos(phase-0.82+turn.x*4.6-turn.y*2.2)),12.0);
	float rays=bell01(q.x*0.65)*bell01(q.y/17.0)+bell01(q.y*0.65)*bell01(q.x/13.0);
	float flash=min(1.0,pulse*(rays+0.56*exp(-dot(q,q)/42.0)));
	float alpha=coverage+(1.0-coverage)*flash;
	vec3 shine=mix(tint,vec3(1),smoothstep(0.0,0.72,flash));
	return vec4((metal*coverage*(1.0-flash)+shine*flash)/max(alpha,0.001),alpha);
}

vec3 room_light(vec3 base,vec2 uv,vec2 turn){
	float s=uv.x+0.32*uv.y+0.73*turn.x-0.45*turn.y;
	float gleam=pow(max(0.0,cos(s*11.0)),6.0);
	float grooves=0.5+0.5*cos(uv.x*790.0+uv.y*96.0);
	vec2 q=(uv-vec2(0.43,0.08)+0.08*turn)*vec2(3.5,7.0);
	vec3 rays=vec3(1.0,0.53,0.39)*exp(-dot(q,q))*0.46+pearl01(s*13.0+uv.y*5.0)*gleam*(0.10+0.04*grooves);
	return base+(1.0-base)*rays*window_film;
}

vec3 cinema_expression(vec2 uv,float amount){
	vec4 mask=texture(window_matte,uv);
	if(mask.a<0.001){return vec3(0);}
	vec2 p=uv*SIZE01;
	bool left=p.x<536.0;
	vec2 eye_pos=left?p-vec2(498,408):p-vec2(615,451);
	eye_pos.y-=eye_pos.x*(left?0.42:0.22);
	float lids=1.0-smoothstep(0.75,1.0,length(eye_pos/(left?vec2(35,24):vec2(46,28))));
	vec2 lip=left?p-vec2(514,482):p-vec2(561,511);
	if(left){lip.y-=lip.x*0.78;}
	float mouth=1.0-smoothstep(0.70,1.0,length(lip/vec2(25,14)));
	// Register both drawings to the intermediate lash and lip positions as in Card03.
	// The lower lid stays fixed while the upper lid moves down over the iris.
	float drop=left?3.5:12.5-7.0*smoothstep(3.0,24.0,eye_pos.x);
	float upper=smoothstep(-26.0,-9.0+drop*amount,eye_pos.y)
		*(1.0-smoothstep(-5.0+drop*amount,17.0,eye_pos.y));
	vec2 motion=vec2(0.0,drop*lids*upper);
	// The right smile grows from 13 to 34 pixels. Keep the inner corner anchored.
	float arc=clamp((p.x-545.0)/mix(13.0,34.0,amount),0.0,1.0);
	vec2 smile_motion=vec2(21.0*arc,arc*(16.0*(1.0-arc)-11.0));
	motion+=mouth*(left?vec2(-1.5,2.6*clamp(lip.x/16.0,-1.0,1.0)):smile_motion);
	vec2 before=uv-motion*amount/SIZE01;
	vec2 after=uv+motion*(1.0-amount)/SIZE01;
	vec3 rest=hair_fill(texture(paint,before).rgb,before);
	vec3 smile=texture(smile_art,after).rgb;
	smile*=left?vec3(0.745,0.762,0.815):vec3(0.924,0.919,0.933);
	// Leave the temple free for the moving forelock. The matte's red channel
	// continues the closed lash where the painted lock crosses the eye.
	if(!left && p.x>628.0){
		vec3 skin=mix(vec3(0.745,0.418,0.342),vec3(0.010,0.006,0.007),texture(window_matte,after).r);
		smile=mix(smile,skin,smoothstep(628.0,634.0,p.x));
	}
	vec2 cheek=left?(p-vec2(484,436))/vec2(34,19):(p-vec2(601,480))/vec2(41,18);
	float blush=exp(-dot(cheek,cheek));
	smile=mix(smile,vec3(0.92,0.038,0.054),0.22*blush);
	float warm=max(mouth,1.0-smoothstep(0.56,1.29,length(cheek)));
	float weight=max(lids,warm)*amount;
	return mix(rest,smile,weight);
}

vec3 material01(vec3 c,vec2 p,vec3 camera){
	vec3 shape=surface01(p);
	// Derive the normal from the same height field as the displaced vertices.
	// Texture Y increases downwards, hence the positive second slope.
	vec3 n=normalize(vec3(-shape.y,shape.z,cinema_part==PEOPLE?0.70:0.84));
	vec3 view=normalize(cinema_part==PEOPLE?camera:camera-local_position);
	vec3 light=normalize(vec3(-0.51,0.66,0.89));
	vec3 half_ray=normalize(light+view);
	float curve=smoothstep(1.0,12.0,shape.x);
	float facing=max(0.0,dot(n,half_ray));
	float diffuse=dot(n,light)-light.z;
	vec3 shaded=c*max(0.40,1.0+0.94*diffuse);
	if(cinema_part==PEOPLE){return shaded+0.052*pow(facing,18.0)*curve;}
	bool rose=cinema_part==ROSE;
	float fabric=rose?texture(window_matte,p/SIZE01).r:smoothstep(0.008,0.040,c.b-c.r);
	float thread=rose?smoothstep(0.026,0.18,c.g)*smoothstep(0.115,0.40,c.r):smoothstep(0.06,0.34,c.b);
	// Only shade the textile. Sample the reflected direction, so the foil
	// rolls around each cup independently and loses energy towards the seam.
	vec3 ray=reflect(-view,n);
	float axis=dot(ray,rose?vec3(0.83,0.44,0.0):vec3(0.75,-0.56,0.0));
	float band=bell01((axis+(rose?0.07:0.39))*4.6);
	float phase=axis*7.8+ray.y*2.3;
	float lobe=pow(facing,15.0);
	float light_side=smoothstep(0.51,0.94,facing)*smoothstep(0.04,0.64,dot(n,view));
	float weave=pow(0.5+0.5*sin(0.57*p.x-0.40*p.y+phase),5.0);
	vec3 tint=rose?mix(vec3(1,0.17,0.33),vec3(1,0.72,0.20),0.5+0.5*cos(phase))
		:mix(vec3(0.10,0.68,1),vec3(0.78,0.26,1),0.5+0.5*sin(phase));
	float silk=(0.12*lobe+0.06*band)*(rose?0.60:1.0);
	float lace=thread*(0.26*lobe+0.14+band*(0.28+0.21*weave))*(rose?0.78:1.0);
	vec3 base=mix(c,shaded,fabric);
	vec3 film=tint*(silk+lace)*light_side*curve*fabric*window_film;
	return base+(1.0-base)*film;
}

// Chrome trim and the painted housing catch a moving softbox along their bevels.
vec4 frame01(vec2 p,vec2 turn){
	float hole=texture(opening_matte,p/SIZE01).a*smoothstep(60.0,88.0,p.y);
	float margin=min(p.x,960.0-p.x);
	float rim=mix(10.0,4.0,smoothstep(980.0,1040.0,p.y));
	float extra=480.0*(CASE_BLEED/FIT01-1.0);
	float edge=(margin+extra)*rim/(rim+extra);
	vec2 src=p;
	if(margin<rim){src.x=p.x<480.0?edge:960.0-edge;}
	vec3 base=texture(paint,src/SIZE01).rgb;
	float side=sign(p.x-480.0);
	float jamb=p.x<480.0?44.0+0.019*p.y:43.0+0.000016*(p.y-520.0)*(p.y-520.0);
	float along=p.y/1200.0+side*turn.x*0.94-turn.y*1.24;
	float roll=bell01((along-0.35)*6.4)+0.55*bell01((along-0.81)*13.0);
	float bevel=bell01((margin-jamb+10.0-5.0*side*turn.x)/5.0);
	float sides=1.0-smoothstep(1045.0,1112.0,p.y);
	float lower=p.y-1105.0+0.010*p.x;
	float lip=bell01((lower-14.0+22.0*turn.y)/8.0)*smoothstep(44.0,112.0,margin);
	float across=bell01((p.x-401.0+turn.x*830.0)/102.0);
	float metal=roll*(0.078+0.51*bevel)*sides+lip*(0.08+0.61*across);
	base+=(1.0-base)*vec3(0.63,0.91,1.0)*metal*window_film;
	return vec4(base,1.0-hole);
}

// Resample only the original horizontal strip. Reflected light slides across
// the polished top while the back edge and the front contact shadow stay put.
vec4 counter01(vec2 uv,vec2 turn){
	float x=mix(22.0,952.0,uv.x);
	float v=uv.y*76.0/56.0;
	float y=uv.y*76.0;
	float ripple=sin(y*1.45)+0.52*sin(y*3.1);
	float offset=turn.x*(270.0+56.0*v)+turn.y*46.0;
	float across=(x-480.0)/400.0;
	float falloff=max(0.0,1.0-across*across);
	float rx=clamp(x+(offset+ripple*1.6)*falloff,86.0,875.0);
	float ry=1055.5-0.010*rx+clamp(v,0.0,1.0)*42.0;
	vec3 base=texture(paint,vec2(rx,ry)/SIZE01).rgb;
	float light=bell01((rx-405.0)/64.0);
	float band=bell01((y-24.0+turn.y*76.0+ripple*1.8)/9.0);
	float sheen=light*(0.16+band*0.38)+band*0.13;
	float line=bell01((y-2.0)/1.2)*bell01((x-525.0+turn.x*970.0)/178.0);
	base*=0.94-0.26*smoothstep(0.86,1.12,v)-0.16*bell01(y/3.0);
	base+=vec3(1.0,0.86,0.69)*(sheen+line*0.7)*window_film;
	return vec4(base,1.0);
}

vec4 glass01(vec2 uv,vec2 turn){
	vec2 p=uv*SIZE01;
	float pane=texture(opening_matte,uv).a*(1.0-smoothstep(counter_back(p.x)-1.0,counter_back(p.x),p.y));
	pane*=smoothstep(94.0,108.0,p.y);
	if(pane<0.001){return vec4(0);}
	// The observer is reflected on the near side, moving against the room.
	vec2 q=(uv-vec2(0.679,0.116)+turn*vec2(0.57,0.17))/vec2(0.211,0.398);
	float shadow=0.0;
	for(int i=-1;i<=1;i++){
		for(int j=-1;j<=1;j++){
			shadow+=texture(window_matte,q+vec2(float(i)*0.019,float(j)*0.009)).a/9.0;
		}
	}
	shadow*=smoothstep(0.0,0.085,q.x)*(1.0-smoothstep(0.91,1.0,q.x))*(1.0-smoothstep(0.42,0.92,q.y));
	float stripe=uv.x+0.51*uv.y-0.67*turn.x+0.26*turn.y;
	float face=1.0-0.78*(1.0-smoothstep(0.08,0.24,length((uv-vec2(0.55,0.39))*vec2(0.84,1.18))));
	float bright=(0.076*bell01((stripe-0.98)*25.0)+0.10*bell01((stripe-1.05)*155.0)+0.043*bell01((stripe-0.962)*8.0))*face;
	vec2 lamp=(uv-vec2(0.43,0.096)+turn*0.2)*vec2(3.6,7.0);
	float glow=0.17*exp(-dot(lamp,lamp));
	vec2 star=uv-vec2(0.41,0.123)+turn*vec2(0.18,0.06);
	glow+=0.65*bell01(star.x*260.0)*bell01(star.y*18.0)+0.47*bell01(star.x*14.0)*bell01(star.y*430.0);
	float phase=13.0*stripe+turn.y*6.0;
	float film=0.007+0.034*pow(max(0.0,cos(phase*1.4+uv.y*7.0)),12.0);
	float opacity=shadow*0.34+bright+glow+film;
	vec3 light=vec3(0.015,0.019,0.047)*shadow*0.34+vec3(0.67,0.90,1)*bright+vec3(1,0.72,0.48)*glow+pearl01(phase)*film;
	return vec4(light/opacity,pane*min(0.64,opacity*window_film));
}

vec4 cinema_paint(vec4 c,vec2 uv,vec3 camera){
	vec2 p=uv*SIZE01;
	vec2 turn=normalize(camera).xy;
	if(cinema_part==ROOM){
		vec2 src=(uv-0.5)*vec2(1.12,1.06)+0.5;
		src.x=clamp(src.x,0.115,0.882);
		src.y+=0.047*smoothstep(0.54,0.80,src.y);
		c.rgb=room_light(texture(paint,src).rgb,src,turn);
	}else if(cinema_part==DRAPES){
		float edge=min(p.x,960.0-p.x);
		float border=mix(123.0,97.0,smoothstep(0.0,140.0,p.y));
		c.a=1.0-smoothstep(border-1.5,border+0.5,edge);
		float shift=curtain_motion(p,fx_gradient_time).z;
		float fold=edge*0.205+0.12*shift+0.003*p.y;
		float rib=0.74*sin(fold)+0.26*sin(2.0*fold+0.6);
		float shading=0.90+0.21*rib+0.072*turn.x*cos(fold);
		shading*=1.0-0.21*smoothstep(border-6.0,border,edge);
		c.rgb*=shading*(1.0+0.010*shift);
		// Satin glints follow the moving ribs, with opposite normals across the opening.
		float slope=sign(480.0-p.x)*(0.74*cos(fold)+0.52*cos(2.0*fold+0.6));
		vec3 normal=normalize(vec3(-slope,0.06,1.0));
		vec3 ray=reflect(normalize(local_position-camera),normal);
		float shine=bell01((ray.x-0.36*ray.y+0.24)*3.5);
		float ridge=smoothstep(-0.68,0.54,rib);
		float sweep=cos(0.013*p.y+0.19*shift+turn.y*8.0+turn.x*5.0);
		vec3 tint=pearl01(ray.x*5.2+ray.y*2.0+sweep*2.3);
		float foil=ridge*(0.25+0.56*shine)*(0.78+0.22*sweep)*window_film;
		// Even the pale pink highlights retain the complementary colour of the film.
		c.rgb=mix(c.rgb,0.32+0.68*tint,0.38*foil);
		c.rgb+=(1.0-c.rgb)*tint*foil;
	}else if(cinema_part==PEOPLE){
		c.a=texture(window_matte,uv).a;
		c.rgb=hair_fill(c.rgb,uv);
		vec4 repair=texture(arm_underpaint,uv);
		c.rgb=mix(c.rgb,repair.rgb,repair.a);
		c.rgb=material01(restore01(c.rgb,uv),p,camera);
	}else if(cinema_part==OUTFIT){
		c.a=texture(window_matte,uv).a;
		// Feather the bare shoulder into the original arm below the resting hand.
		float shoulder=smoothstep(699.0,740.0,p.y)*(1.0-smoothstep(807.0,823.0,p.y));
		c.a*=1.0-shoulder*smoothstep(752.0,769.0,p.x)*(1.0-smoothstep(814.0,830.0,p.x));
		c.rgb=material01(c.rgb,p,camera);
	}else if(cinema_part==ROSE){
		c.a=texture(window_matte,uv).a;
		float skin=1.0-smoothstep(755.0,782.0,p.y);
		c.rgb*=mix(vec3(1),vec3(0.745,0.762,0.815),skin);
		c.rgb=material01(c.rgb,p,camera);
	}else if(cinema_part==FORELOCK){
		c=forelock_paint(uv);
	}else if(cinema_part==CINEMA_SMILE || cinema_part==HAIR || cinema_part==ARMS){
		c.a=texture(window_matte,uv).a;
		if(cinema_part==ARMS){c.rgb=restore01(c.rgb,uv);}
	}else if(cinema_part==EARRINGS){
		c=earrings01(p,turn);
	}else if(cinema_part==COUNTER){
		c=counter01(uv,turn);
	}else if(cinema_part==FRAME || cinema_part==GLASS){
		p=((uv-0.5)*SIZE01*CASE_BLEED+0.5*SIZE01-CENTER01)/FIT01+0.5*SIZE01;
		if(cinema_part==FRAME){c=frame01(p,turn);}
		else{c=glass01(p/SIZE01,turn);}
	}
	return c;
}
