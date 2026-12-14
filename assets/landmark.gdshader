shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;

// Architectural modules occupy discrete atlas cells. Explicit gradients keep
// mip selection stable where a bay wraps to the next window.
uniform sampler2D facade_atlas : source_color, filter_linear_mipmap, repeat_disable;
uniform bool has_atlas = false;
uniform sampler2D wall_color : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D wall_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D wall_rough : filter_linear_mipmap, repeat_enable;
uniform bool textured = false;
uniform int architecture = 0;
varying vec3 world_p;
void vertex() { world_p=(MODEL_MATRIX*vec4(VERTEX,1.0)).xyz; }

float hash_cell(vec2 p){
    vec3 v=fract(p.xyx*vec3(.1031,.1030,.0973));
    v+=dot(v,v.yzx+33.33);
    return fract((v.x+v.y)*v.z);
}
vec3 bay(vec2 p,vec2 origin,vec2 scale,vec2 grid){
    return textureGrad(facade_atlas,origin+clamp(p,vec2(.014),vec2(.986))*scale,
                       dFdx(grid)*scale,dFdy(grid)*scale).rgb;
}
vec3 masonry(vec2 uv) {
    vec2 courses=uv/vec2(.34,.103);
    courses.x+=mod(floor(courses.y),2.0)*.5;
    vec2 edge=abs(fract(courses)-.5);
    float joint=max(smoothstep(.459,.5,edge.x),smoothstep(.415,.5,edge.y));
    float fade=smoothstep(.2,1.1,fwidth(courses.y));
    return mix(mix(vec3(.33,.085,.044)*(.74+hash_cell(floor(courses))*.48),
                   vec3(.38,.256,.18),joint),vec3(.32,.096,.053),fade);
}
vec3 dial(vec2 p,vec3 base){
    vec2 q=(p-.5)*vec2(1.0,1.35);
    float radius=length(q);
    float theta=atan(q.y,q.x);
    vec3 gold=vec3(.93,.59,.14);
    vec3 face=vec3(.025,.037,.048);
    if(radius>.35 || (radius>.27 && cos(12.0*theta)>.93))face=gold;
    if((abs(q.x+.34*q.y)<.012 && q.y>-.025 && q.y<.26) ||
       (abs(q.y-.54*q.x)<.015 && q.x<.025 && q.x>-.195))face=gold;
    return mix(face,base,smoothstep(.375,.385,radius));
}
// Gold plaster, pale archivolts and dark timber doors on the station.
vec3 station_bay(vec2 st, bool entry){
    vec2 p=vec2(abs(st.x-.5)*2.0,st.y);
    float arch=max(p.x,1.86*max(p.y-.52,0.0)+.46*p.x*p.x+.38*p.x);
    vec3 ochre=vec3(.867,.422,.105);
    if(arch>.97)return ochre;
    if(arch>.79)return arch>.925 || arch<.826 ? vec3(.61,.265,.054):vec3(1.,.693,.342);
    if(!entry && st.y<.073)return vec3(.96,.693,.42);
    vec3 glass=mix(vec3(.023,.037,.053),vec3(.15,.23,.29),st.y);
    if(entry)glass=st.y<.34?vec3(.085,.035,.017):vec3(.40,.213,.066);
    if(p.x<.057 || p.x>.70 || abs(p.x-.4)<.035 ||
       abs(st.y-.54)<.022 || abs(st.y-.31)<.012)glass=vec3(.081,.046,.023);
    return glass;
}

// Ribbon windows wrap the historic rounded corners. Keep the glazed panels
// aligned across short OSM edges and the two recessed roof terraces.
vec3 renoma_bay(vec2 uv, bool terrace, bool extension){
    vec2 slab=uv/vec2(.51,.255);
    float seam=max(smoothstep(.462,.5,abs(fract(slab.x)-.5)),smoothstep(.436,.5,abs(fract(slab.y)-.5)));
    vec3 ceramic=vec3(.60,.473,.335)*(.86+.24*hash_cell(floor(slab))-.27*seam);
    if(extension)ceramic=vec3(.52,.497,.451)*(.89+.13*hash_cell(floor(slab))-.18*seam);
    bool shop=uv.y<4.4 && !terrace;
    float height=shop?uv.y/4.4:fract((uv.y-4.4)/3.46);
    if(terrace)height=fract((uv.y-21.7)/3.34);
    float x=fract(uv.x/(shop?2.45:1.55));
    float low=shop?.055:.24;
    if(height<.038 || abs(height-.88)<.022)return vec3(.163,.132,.096);
    if(height<low || height>.87)return ceramic;
    if(x<.052 || height<low+.04 || height>.81 || abs(height-.69)<.017 || abs(x-.5)<.013)
        return vec3(.056,.046,.044);
    if(!shop && !extension && mod(uv.x,9.3)<1.55)return vec3(.117,.079,.062)*(1.+.4*sin(uv.x*33.));
    float variation=hash_cell(floor(uv/vec2(1.55,3.46)));
    vec3 glass=mix(vec3(.039,.075,.096),vec3(.19,.328,.429),height);
    if(variation>.905 && shop)glass=vec3(.7,.369,.109);
    return glass*(.67+.55*variation);
}

void fragment(){
    vec2 grid=UV/max(UV2,vec2(.25));
    vec2 cell=fract(grid);
    float floors=round(COLOR.a*255.0);
    float seed=floor(hash_cell(floor(MODEL_MATRIX[3].xz))*251.0);
    float rnd=hash_cell(floor(grid)+vec2(seed,13.0));
    vec3 tint=COLOR.rgb;
    vec3 color=tint;
    float gloss=0.0;
    float rough=.82;
    vec3 bump=vec3(0,0,1);
    int part=int(round(-UV2.x));
    if(UV2.x<0.0){
        // Extra skyline faces use local [0,1] coordinates.
        vec2 face_uv=vec2(UV.x,1.0-UV.y);
        vec2 metres=vec2(world_p.x+world_p.z,world_p.y);
        if(part<11)color=masonry(metres);
        if((part==2 || part==3) && has_atlas){
            vec2 st=(face_uv-.5)*vec2(1.0,1.32)+.5;
            vec3 arch=bay(st,vec2(part==3?.5:0.0,0.0),vec2(.5,.498),st);
            color=mix(color,arch,smoothstep(0.0,.045,min(st.y,1.0-st.y)));
        }
        if(part==4){
            vec2 tile=vec2((world_p.x+world_p.z)*4.0,world_p.y*4.5);
            color=vec3(.36,.086,.036)*(.85+.27*hash_cell(floor(tile)));
            color*=.79+.21*smoothstep(.0,.17,fract(tile.y));
        }
        if(part==5)color=vec3(.055,.175,.156)*(.74+.26*smoothstep(.0,.09,fract(UV.x*5.0)));
        if(part==6)color=vec3(.68,.56,.4);
        if(part==7){
            vec2 uv=UV;
            if(architecture==16 || architecture==19){
                uv.y=(uv.y-.5)*.566+.5;
                color=architecture==16?vec3(.184,.169,.151):color;
            }
            color=dial(uv,color);
        }
        if(part==10){
            float x=abs(UV.x-.5);
            float arch=length(vec2(x+.25,max(0.0,UV.y-.48)*1.65));
            if(arch<.62){
                color=vec3(.113,.041,.016)*(.54+.46*step(.06,fract(UV.x*18.0)));
                if(x<.01 || fract(UV.y*5.0)<.045)color=vec3(.026,.023,.02);
                if(abs(x-.066)<.015 && abs(UV.y-.155)<.019)color=vec3(.85,.55,.18);
            }else if(arch<.74){
                color=vec3(.49,.36,.25)*(.66+.34*cos(arch*163.0));
            }
        }
        if(part==9){
            color=vec3(.67,.54,.39);
            if(has_atlas){
                vec2 st=(face_uv-.5)*vec2(1.48,1.14)+.5;
                vec3 dormer=bay(st,vec2(.5,.502),vec2(.5,.498),st);
                color=mix(color,dormer,smoothstep(.01,.06,min(min(st.x,1.0-st.x),min(st.y,1.0-st.y))));
            }
        }
        if(part>=11 && part<=17){
            // Sand-coloured cast concrete with grouped amber glazing.
            color=vec3(.67,.553,.403)*(.91+.09*hash_cell(floor(world_p.xz*4.0)));
            if(part==12 || part==16 || part==14 || part==17){
                vec2 bay_uv=vec2(fract(UV.x*(part==12?3.0:1.0)),UV.y);
                vec2 window=(bay_uv-.5)*vec2(part==12?1.27:1.85,part==16?1.6:1.24)+.5;
                if(part==14)window.y=UV.y;
                float edge=min(min(window.x,window.y),min(1.0-window.x,1.0-window.y));
                color*=.7+.3*smoothstep(0.0,.22,1.0-UV.y);
                if(edge>.0){
                    color=part==12?mix(vec3(.20,.102,.049),vec3(.68,.436,.148),window.y):vec3(.054,.095,.105);
                    gloss=.5;
                    if(part==14)color=vec3(.117,.033,.021);
                    if(edge<.04 || abs(window.x-.5)<.023 || abs(fract(window.y*3.0)-.5)>.459)
                        color=vec3(.096,.042,.026);
                }
                if(part==17 && UV.y<.41 && abs(UV.x-.5)<.36 &&
                   (UV.y<.065 || abs(UV.y-.386)<.02 || fract(UV.x*18.0)<.17))color=vec3(.058,.034,.027);
                if(UV.y<.055)color*=.56;
            }
            if(part==13)color=vec3(.16,.137,.116)*(.65+.35*smoothstep(.0,.02,fract(UV.x*7.0)));
            if(part==15){
                color=vec3(.49,.53,.58)*(.73+.27*smoothstep(.0,.065,fract(world_p.y*.8)));
                gloss=.78;
            }
        }
        if(part==8)color=vec3(.61,.67,.68)*(.7+.3*smoothstep(0.0,.04,fract(UV.x*12.0)));
            if(part>=18){
            float patina=hash_cell(floor(world_p.xy*8.0+world_p.z*3.0));
            color=vec3(.76,.71,.61);
            if(part==19)color=vec3(.083,.064,.057);
            if(part==20)color=mix(vec3(.096,.062,.047),vec3(.243,.095,.044),patina*.58);
            if(part==21)color=vec3(.234,.248,.251);
            if(part==22)color=vec3(.53,.04,.019);
            if(part==23){
                color=mix(vec3(.025,.051,.07),vec3(.23,.365,.4),UV.y);
                if(fract(UV.x*4.0)<.086 || fract(UV.y*2.0)<.055)color=vec3(.061,.067,.071);
                gloss=.59;
            }
            if(part==24)color=vec3(.024,.022,.021);
            if(part==25)color=vec3(.97,.56,.11);
            if(part==26)color=vec3(.52,.46,.39);
            if(part==27)color=vec3(.33,.018,.028);
            if(part==28 || part==30){
                bool market=part==30;
                color=market?masonry(metres):vec3(.69,.53,.355);
                vec2 d=(UV-vec2(.5,.46))*vec2(market?3.5:2.79,3.35);
                float arch=length(vec2(d.x,max(d.y,0.0)));
                if(arch<.96 && UV.y>(market?.34:.055)){
                    color=vec3(.024,.049,.079)*(.47+UV.y);
                    if(fract(d.x*7.0)<.13 || fract(d.y*3.5)<.081)color=vec3(.24,.138,.079);
                    if(!market && d.y<0.0)color=vec3(.107,.058,.033)*(.54+.46*step(.06,fract(UV.x*8.0)));
                }else if(arch<1.135 && (!market || UV.y>.35)){
                    color=vec3(.81,.683,.53);
                    if(d.y>0.0 && fract(atan(d.y,d.x)*6.0)<.036)color*=.48;
                }
                if(market && abs(d.x)<.45 && UV.y<.37)color=vec3(.076,.045,.02);
            }
            if(part==29)color=mix(vec3(.027,.068,.017),vec3(.157,.29,.042),patina);
            if(part==31){
                vec2 t=vec2(fract(UV.x*4.0),UV.y);
                color=architecture==20?vec3(.422,.123,.052):vec3(.755,.58,.325);
                if(t.x>.18 && t.x<.82 && t.y>.12 && t.y<.84){
                    color=vec3(.074,.109,.147);
                    if(abs(t.x-.5)<.04 || abs(t.y-.56)<.04)color=vec3(.57,.53,.45);
                }
                if(t.x<.076 || t.y<.09)color=vec3(.81,.74,.58);
            }
            if(part==32)color=vec3(.058,.071,.089)*(.70+.30*smoothstep(.0,.04,fract(UV.x*15.0)));
            if(part==33)color=vec3(.88,.854,.79)*(.73+.27*smoothstep(.01,.19,UV.y));
            if(part==34){
                vec2 rail=fract(vec2(dot(world_p.xz,vec2(.919,-.394)),dot(world_p.xz,vec2(.394,.919)))/vec2(2.35,.49));
                color=vec3(.137,.174,.198)*(.6+.4*step(.045,min(rail.x,rail.y)));
            }
            if(part==35 && length((vec2(fract(UV.x*6.0),UV.y)-vec2(.5,.37))*vec2(1.0,1.7))<.32)
                color=vec3(.029,.039,.045);
            if(part==36)color=vec3(.867,.422,.105);
            if(part==37)color=vec3(1.,.684,.329);
            if(part==38 || part==39)color=station_bay(UV,part==38);
            if(part==40){
                color=renoma_bay(vec2(world_p.x+world_p.z,world_p.y-4.24),true,false);
                gloss=.38;
            }
            if(part==41){
                vec2 block=metres/vec2(1.03,.49);
                block.x+=.5*mod(floor(block.y),2.0);
                color=vec3(.655,.573,.473)*(.88+.2*hash_cell(floor(block)));
                if(min(fract(block.x),fract(block.y))<.027)color*=.69;
            }
            if(part==42){
                vec2 pane=fract(metres/vec2(1.32,2.4));
                color=mix(vec3(.035,.047,.058),vec3(.146,.246,.31),UV.y);
                if(pane.x<.066 || pane.y<.034)color=vec3(.026,.023,.02);
                gloss=.74;
            }
            if(part==43)color=vec3(.075,.141,.129);
            if(part==44){
                color=vec3(.056,.097,.128)*(.75+.43*UV.y);
                if(fract(UV.x*3.)<.08 || UV.y<.09 || UV.y>.917 || abs(UV.y-.7)<.025)color=vec3(.75,.655,.52);
            }
            if(part==45)color=vec3(.087,.077,.073);
            if(part==46)color=vec3(1.,.93,.77);
            if(part>18 && part<26)gloss=.45;
            color*=.95+.09*patina;
        }
    }else if(architecture==0 || architecture==8 || architecture==18){
        if(textured){
            vec2 uv=UV/1.5;
            color*=.76+.74*texture(wall_color,uv).r;
            bump.xy=(texture(wall_normal,uv).xy*2.0-1.0)*.22;
            rough=max(.66,texture(wall_rough,uv).r);
        }
        bool shop=grid.y<.999 && architecture!=18;
        bool hall=architecture==8;
        if(UV2.x>0.0 && has_atlas && grid.y<floors){
            float style=mod(seed,4.0);
            float column=mod(style+floor(grid.y)*2.0,4.0);
            float row=mod(seed+floor(grid.y),3.0)<1.0?1.0:0.0;
            if(rnd>.91)row=1.0-row;
            if(architecture==18){
                column=grid.y<1.0?0.0:1.0;
                row=0.0;
            }
            if(shop){
                column=mod(style+floor(grid.x/2.0),4.0);
                row=mod(floor(grid.x)+floor(seed*.23),4.0)==1.0 ? 3.0 : 2.0;
            }
            vec2 st=vec2(cell.x,1.0-cell.y);
            vec2 scale=vec2(.25,.25);
            vec2 offset=vec2(column,row)*scale;
            // Measured seams of the ground floor and portals in rynek.png.
            if(row==2.0){offset.y=.501;scale.y=.222;}
            if(row==3.0){offset.y=.727;scale.y=.272;}
            if(hall){
                offset=vec2(shop?0.0:.5,.502);
                scale=vec2(.5,.498);
            }
            vec2 bay_size=shop?vec2(1.12,1.04):vec2(1.15,1.29);
            if(hall)bay_size=shop?vec2(1.03,1.06):vec2(1.31,1.34);
            st=(st-.5)*bay_size+.5;
            if(shop)st.y-=.5*(bay_size.y-1.0);
            vec3 detail=bay(st,offset,scale,grid*bay_size);
            vec2 margin=min(st,1.0-st);
            float mask=smoothstep(.0,.035,min(margin.x,shop?st.y:margin.y));
            // Preserve bright surrounds and dark window glass when tinting plaster.
            float edges=smoothstep(.28,.49,abs(st.x-.5));
            float plaster=smoothstep(.34,.63,detail.r)*edges;
            detail*=mix(vec3(1.0),tint*1.52,plaster);
            color=mix(color,detail,mask);
            bump.xy*=1.0-mask;
            gloss=mask*(1.0-smoothstep(.085,.29,detail.r))*.47;
        }
        float band=1.0-smoothstep(.017,.041,min(cell.y,1.0-cell.y));
        color=mix(color,(hall?vec3(.15,.102,.069):vec3(.82,.74,.57))*(.69+.31*step(.5,cell.y)),band);
        if(grid.y>=floors){
            // Trim follows the sloped gable. Do not slice regular windows in half.
            color*=.96+.04*cos(UV.x*2.15);
            if(grid.y-floors<.07)color*=.48;
        }
        if(architecture==18){
            if(cell.x<.077 && UV.y<20.5)color=vec3(.82,.717,.484);
            if(UV.y>20.3)color=vec3(.069,.08,.096);
            if(abs(UV.y-20.2)<.32 || abs(UV.y-6.82)<.18)color=vec3(.73,.612,.396);
        }
        if(UV.y<.2)color*=.56;
    }else if(architecture==7 || architecture==14){
        color=masonry(UV);
        if(UV2.x>0.0 && has_atlas){
            float rows=max(1.0,round(UV2.y/17.0));
            vec2 t=vec2(grid.x,grid.y*rows);
            vec2 st=(vec2(fract(t.x),1.0-fract(t.y))-.5)*vec2(1.04,1.52)+vec2(.5,.60);
            vec3 arch=bay(st,vec2(0),vec2(.5,.498),t*vec2(1.04,1.52));
            float edge=min(min(st.x,1.0-st.x),min(st.y,1.0-st.y));
            color=mix(color,arch,smoothstep(.0,.095,edge));
        }
        if(UV.y<.7)color=vec3(.34,.25,.18);
        if(UV.y<.21 || abs(UV.y-.7)<.075 || abs(UV.y-UV2.y+.52)<.16)color*=.6;
    }else if(architecture==9){
        // Shopping centre: a recessed glass arcade, warm cladding and fins.
        vec2 sheet=fract(UV/vec2(2.2,1.05));
        color=tint*(.67+.33*smoothstep(.0,.026,min(sheet.x,sheet.y)));
        if(UV.y<5.4 || mod(UV.x,36.0)<8.7){
            vec2 pane=fract(UV/vec2(1.65,2.7));
            color=mix(vec3(.047,.105,.139),vec3(.23,.395,.47),pane.y);
            gloss=.78;
            if(pane.x<.045 || pane.y<.038)color=vec3(.38,.42,.42);
        }
        if(UV.y>5.35 && UV.y<5.9)color=vec3(.31,.051,.035);
        if(UV.y>11.8)color=vec3(.19,.21,.23);
        if(UV.y<5.4){
            float opening=mod(UV.x,17.0);
            color*=.62+.38*smoothstep(.0,1.0,5.4-UV.y);
            if(opening<3.6 && UV.y<3.35){
                color*=.54;
                if(abs(fract(opening/1.8)-.5)>.476 || abs(UV.y-3.24)<.07)color=vec3(.58,.58,.55);
                if(abs(opening-1.8)<.22 && abs(UV.y-1.25)<.09)color=vec3(.75,.77,.71);
            }
        }
    }else if(architecture==10 || architecture==11){
        bool pencil=architecture==11;
        vec2 t=cell;
        if(pencil)t=fract(vec2(UV.x/2.5,grid.y));
        color=tint*(.76+.24*smoothstep(.0,.065,t.y));
        if(!pencil && mod(floor(grid.x),7.0)<2.0)color=vec3(.68,.29,.145);
        if(t.y>.21 && t.y<.87 && (pencil || (t.x>.1 && t.x<.9))){
            color=mix(vec3(.037,.067,.088),vec3(.18,.28,.34),rnd*.6+t.y*.35);
            if(rnd>.65 && t.x<.46)color=mix(color,vec3(.42,.37,.31),.65);
            if(t.x<.045 || abs(t.x-.5)<.018 || abs(t.y-.67)<.018)color=vec3(.6,.62,.56);
            gloss=.45;
        }
        if(pencil && t.y<.19)color*=.46;
        if(!pencil && grid.y<1.0){
            color*=.57;
            if(UV.x>4.0 && UV.x<9.0)color=vec3(.06,.12,.17)*(.5+step(.05,fract(UV.x/1.2)));
        }
        if(UV2.x==0.0)color=tint;
    }else if(architecture==12){
        vec2 panel=fract(UV/vec2(2.6,1.23));
        color=tint*(.44+.56*smoothstep(.0,.015,min(panel.x,panel.y)));
        if(UV.y<4.2){
            float mosaic=hash_cell(floor(UV*11.0));
            color=mix(vec3(.54,.075,.009),vec3(.99,.44,.038),mosaic);
            if(mod(UV.x,24.0)<7.8){
                color=vec3(.034,.12,.146)*(.65+.35*panel.y);
                gloss=.76;
            }
        }
    }else if(architecture==16 || architecture==19 || architecture==20){
        bool museum=architecture==20;
        bool market=architecture==19;
        bool station=architecture==16;
        vec2 st=market?vec2(cell.x,fract(grid.y/3.0)):cell;
        if(!station)color=masonry(UV);
        if(museum){
            vec2 wall=vec2(world_p.x+world_p.z,UV.y);
            float leaves=hash_cell(floor(wall*7.0));
            float height=9.0+7.0*cos(wall.x*.51)+2.4*sin(wall.x*1.12)+leaves*2.8;
            if(wall.y<height)color=mix(vec3(.022,.058,.011),vec3(.18,.252,.038),leaves);
        }
        if(station && st.y<.05)color*=.72;
        vec2 t=(st-vec2(.5,.58))*vec2(market?2.54:3.72,market?5.4:3.98);
        float arch=length(vec2(t.x,max(0.0,t.y)));
        if(arch<1.0 && st.y>.196){
            color=mix(vec3(.028,.039,.059),vec3(.176,.239,.278),st.y*.86);
            if(abs(t.x)<.048 || abs(st.y-.565)<.019 || (market && fract(st.y*13.0)<.04))color=vec3(.23,.15,.11);
            gloss=.36;
        }else if(arch<1.22 && st.y>.14)color=market?vec3(.215,.054,.023):vec3(.715,.563,.41);
        if(st.y<.035 || st.y>.954 || abs(st.y-.151)<.019)color=vec3(.602,.454,.31);
    }else if(architecture==17){
        vec2 t=fract(UV/vec2(5.58,8.0));
        color=vec3(.49,.446,.379)*(.87+.13*hash_cell(floor(UV*7.0)));
        if(t.x<.066 || t.y>.943)color=vec3(.372,.131,.069);
        if(t.y<.166)color*=.6;
        if(t.x>.16 && t.x<.90 && t.y>.56 && t.y<.82){
            color=vec3(.21,.272,.295)*(.65+.35*step(.091,fract(UV.y*2.6)));
            gloss=.53;
        }
        if(t.x>.31 && t.x<.678 && t.y<.398){
            color=vec3(.097,.091,.081);
            if(fract(UV.y*7.0)<.12)color*=.63;
        }
    }else if(architecture==21){
        float band=fract(UV.y/1.26);
        color=vec3(.464,.403,.366)*(.62+.38*smoothstep(.0,.16,band))*(.89+.15*band);
        if(band>.91)color*=1.33;
        if(UV.y<3.6)color=vec3(.101,.113,.108);
        if(UV.y>16.92)color=vec3(.331,.286,.22);
    }else if(architecture==23){
        bool side=UV2.x>8.18;
        float x=abs(cell.x-.5);
        float aperture=length(vec2(max(0.0,x-(side?.107:.264))*3.0,(cell.y-.585)*1.23));
        color=vec3(.78,.765,.71)*(.57+.43*smoothstep(.0,.31,cell.y));
        if(aperture<.253){
            color=vec3(.05,.074,.096)*(.43+.83*cell.y);
            if(x<.03 || fract(cell.x*6.0)<.052)color=vec3(.54,.55,.561);
            gloss=.35;
        }else if(aperture<.278)color=vec3(.35,.34,.31);
        if(cell.y<.032)color*=.45;
        if(!side && (cell.x<.045 || x<.018))color=vec3(.852,.816,.76);
    }else if(architecture==25){
        color=vec3(.867,.422,.105);
        if(UV2.x>0.)color=station_bay(vec2(cell.x,UV.y/6.2),true);
        if(UV.y>5.85)color=vec3(1.,.693,.342);
    }else if(architecture==26){
        color=renoma_bay(UV,false,world_p.x> -39. && world_p.z>689.);
        gloss=.39;
    }else if(architecture==27){
        vec2 block=UV/vec2(1.05,.48);
        color=tint*(.84+.21*hash_cell(floor(block)));
        if(min(fract(block.x),fract(block.y))<.03)color*=.74;
        if(UV.y>4. && UV.y<10. && cell.x>.21 && cell.x<.79)color=vec3(.057,.092,.13);
    }else if(architecture==28){
        vec2 window=fract(UV/vec2(1.43,3.21));
        color=vec3(.038,.076,.109)*(.73+.83*window.y);
        if(window.x<.116 || window.y<.14)color=vec3(.41,.309,.225);
        if(window.x<.027 || window.y<.036)color=vec3(.102,.087,.07);
        gloss=.58;
    }else if(architecture==29){
        color=tint*.66;
        if(UV.y<2.6 && cell.x>.063 && cell.x<.93)color=vec3(.134,.147,.152)*(.86+.16*step(.14,fract(UV.y*5.)));
    }else if(architecture==13){
        color=tint*(.8+.2*step(.024,fract(UV.y/.44)));
        if(UV.y<1.94){
            color=mix(vec3(.023,.042,.049),vec3(.13,.21,.23),step(.18,fract(UV.x*4.0)));
            if(fract(UV.x/2.4)<.095 || UV.y<.24)color=tint;
        }
    }
    vec3 n=normalize(NORMAL);
    if(dot(n,VIEW)<0.0)n=-n;
    vec3 up=(VIEW_MATRIX*vec4(0,1,0,0)).xyz;
    NORMAL=normalize(n+cross(up,n)*bump.x+up*bump.y);
    ALBEDO=color*.82;
    ROUGHNESS=mix(rough,.25,gloss);
    METALLIC=.18*gloss;
    EMISSION=color*.029;
}
