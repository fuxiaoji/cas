uniform sampler2D grain : repeat_enable, filter_linear_mipmap;
uniform int climate = 0;
uniform int cutout_count = 0;
uniform vec4 cutouts[24];
varying vec2 land_pos;

void vertex(){land_pos=(MODEL_MATRIX*vec4(VERTEX,1.)).xz;}
bool cutout_at(vec2 p){
	for(int i=0;i<cutout_count;i++){
		vec2 d=p-cutouts[i].xy;
		if(dot(d,d)<cutouts[i].z*cutouts[i].z)return true;
	}
	return false;
}
