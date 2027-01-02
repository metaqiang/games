shader_type spatial;
render_mode unshaded, cull_back, shadows_disabled;
uniform sampler2D quote : source_color, filter_linear, repeat_disable;
uniform float seconds = 0.;
uniform float pressure : hint_range(0.,1.) = 0.;
uniform bool line_slip = false;
uniform bool forward_plus = false;
// x = progress through a 260 ms discharge, y = strength.
uniform vec2 discharge = vec2(0.);

vec3 phosphor(vec2 p) {
	vec3 v=texture(quote,p).rgb;
	return v*smoothstep(.28,.85,max(v.g,max(v.b,v.r)));
}
vec3 halo(vec2 p,vec2 r) {
	return phosphor(p+r)+phosphor(p-r)+phosphor(p+vec2(r.x,-r.y))+phosphor(p+vec2(-r.x,r.y));
}
float fleck(vec2 p) {
	vec3 a=fract(p.xyx*vec3(.1031,.11369,.13787));
	a+=dot(a,a.yzx+19.19);
	return fract((a.x+a.y)*a.z);
}
float wear(vec2 p) {
	// Fixed to the glass, not the raster. Narrow scuffs and dust
	// collect on the lower lip, clear of the central price path.
	vec2 cell=p*vec2(251.,143.);
	vec2 dust=fract(cell)-.5;
	float dot_mask=1.-smoothstep(.01,.17,dot(dust,dust));
	float dirt=smoothstep(.89,1.,fleck(floor(cell)))*dot_mask;
	vec2 lines=vec2(p.x+.31*p.y,p.y-.34*p.x)*vec2(18.,193.);
	float stroke=1.-smoothstep(.00,.21,abs(fract(lines.y)-.5));
	float scratch=stroke*sin(PI*fract(lines.x))*smoothstep(.976,1.,fleck(floor(lines)));
	return dirt+.68*scratch;
}
void fragment() {
	// Optical distortion is confined to the faceplate. Its centre and
	// the input grid stay registered with the physical monitor.
	vec2 q=2.*UV-1.;
	vec2 uv=.5+.5*q*(1.+.046*vec2(q.y*q.y,q.x*q.x));
	vec2 footprint=fwidth(uv);
	float t=discharge.x;
	float energy=discharge.y*(1.-t)*(1.-t);
	// A few rows lose horizontal lock while the bell relay closes.
	// The less displaced impression decays behind the moving raster.
	float band=1.-smoothstep(.018,.12,abs(uv.y-(.31+t*.92)));
	float shift=energy*band*(.009*cos(26.*t)+.003*sin(floor(uv.y*78.)*13.7));
	if (line_slip) {
		// Briefly lose lock in a few neighbouring rows, less than one
		// logical dot even at maximum pressure. Glass wear stays fixed.
		float centre=.2+.6*fleck(vec2(floor(seconds*19.),2.7));
		float rows=1.-smoothstep(.006,.037,abs(uv.y-centre));
		float jitter=fleck(vec2(floor(uv.y*480.),centre))*2.-1.;
		shift+=rows*jitter*pressure*(.92/840.);
	}
	uv.x+=shift;
	vec3 rgb=texture(quote,uv).rgb;
	vec2 dot_pitch=vec2(1./840.,1./480.);
	vec3 light=halo(uv,2.1*dot_pitch)*.044+halo(uv,vec2(7.,3.)*dot_pitch)*.024;
	if (energy>0.) {
		light+=energy*(.16+.09*cos(t*33.))*phosphor(uv-vec2(shift+.003,.0));
	}
	rgb+=light*(1.-rgb)*(forward_plus ? .88 : 1.0);
	// Fade the scan and grille independently below their sampling limits
	// so swinging past the tube does not turn the mask into moiré.
	vec2 pitch=vec2(197.,144.);
	vec2 detail=1.-smoothstep(vec2(.32),vec2(.52),footprint*pitch);
	rgb*=1.+.088*detail.y*sin(TAU*pitch.y*uv.y);
	rgb*=1.+.042*detail.x*cos(TAU*(uv.x*pitch.x+vec3(0.,.333,.667)));
	// The bar wraps beyond the bezel. At zero seconds it is off the tube.
	float hum_y=1.24*fract(seconds*.083)-.12;
	rgb*=1.-.032*(1.-smoothstep(0.,.091,abs(uv.y-hum_y)));
	vec2 f=abs(q);
	float edge=pow(f.x,8.)+pow(f.y,8.);
	float rim=smoothstep(.23,1.06,edge);
	rgb*=1.-.20*smoothstep(.47,1.74,dot(q,q))-.42*rim;
	// Banker's shade and the reflected strip beneath it, seen through
	// the convex glass where the quoted prices end.
	vec2 arc=vec2((q.x-.87)*1.55,q.y+.70+.46*(q.x-.84)*(q.x-.84)+.17*(q.x-.87));
	float shade=exp(-dot(arc*vec2(2.7,4.),arc*vec2(2.7,4.)));
	float strip=exp(-abs(arc.y)*48.-arc.x*arc.x*14.);
	vec3 glass=vec3(.014,.035,.032)*rim
		+shade*vec3(.031,.042,.017)+strip*vec3(.108,.067,.028);
	glass+=vec3(.017,.034,.048)*exp(-abs(q.x+.93-.08*q.y*q.y)*32.-q.y*q.y*2.);
	glass+=vec3(.17,.16,.13)*wear(UV)*(.075+rim+.25*smoothstep(.76,1.,q.y));
	if (forward_plus) {
		// Convert display-space reflection & subtle wear into linear space so
		// dark dust specks stay whisper-faint on obsidian CRT glass.
		glass=pow(max(glass,vec3(0.)),vec3(2.2))*.72;
		ALBEDO=rgb+glass*(1.-min(rgb,vec3(1.)));
	} else {
		ALBEDO=rgb+glass*(1.-rgb);
	}
}
