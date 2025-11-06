#import bevy_sprite::mesh2d_vertex_output::VertexOutput
// we can import items from shader modules in the assets folder with a quoted path

struct CustomMaterial {
    screen_resolution: vec2<f32>,
    camera_pos: vec3<f32>,
    camera_angle: vec3<f32>,
    light: vec3<f32>,
    light_color: vec4<f32>,
    fov: f32,
};

@group(1) @binding(0) var<uniform> material: CustomMaterial;
@group(1) @binding(1) var model: texture_3d<u32>;
@group(1) @binding(2) var model_sampler: sampler;
@group(1) @binding(3) var color_palette: texture_2d<f32>;
@group(1) @binding(4) var color_sampler: sampler;
@group(1) @binding(5) var model_mip_1: texture_3d<u32>;
@group(1) @binding(6) var model_mip_1_sampler: sampler;
@group(1) @binding(7) var model_mip_2: texture_3d<u32>;
@group(1) @binding(8) var model_mip_2_sampler: sampler;

const zero = vec3(0.,0.,0.,);
const bound = vec3(128.,128.,128.);

fn calc_normal(p: vec3f, op: vec3u) -> vec3f {
    var normal = vec3f(0.,0.,0.);
    let samples = 2.;
    for (var x: f32 = -samples; x <= samples; x+=1.) {
        for (var y: f32 = -samples; y <= samples; y+=1.) {
            for (var z: f32 = -samples; z <= samples; z+=1.) {
                let new_sample = vec3<u32>(round(p + vec3f(x/samples, y/samples, z/samples)));
                if(all(new_sample == op)) { continue; }
                var v = textureLoad(model, new_sample, 0);
                if(v.r == 0u) {
                    normal += vec3f(f32(x), f32(y), f32(z));
                }
            }
        }
    }
    return normalize(normal);
}

fn calc_normal_alt(p: vec3f, op: vec3u) -> vec3f {
    let d = vec3f(op) - p;

    var largest = 0.;
    if (abs(d.x) > abs(largest)) { largest = d.x; }
    if (abs(d.y) > abs(largest)) { largest = d.y; }
    if (abs(d.z) > abs(largest)) { largest = d.z; }

    if(abs(d.x) == abs(largest)) { if(d.x > 0.){ return vec3f(1.0,0.,0.); } else { return vec3f(-1.0,0.,0.);  } }
    if(abs(d.y) == abs(largest)) { if(d.y > 0.){ return vec3f(0.,1.,0.); } else { return vec3f(0.,-1.,0.);  } }
    if(abs(d.z) == abs(largest)) { if(d.z > 0.){ return vec3f(0.,0.,1.); } else { return vec3f(0.,0.,-1.);  } }

    return vec3f(0.,0.,0.);
}

fn calc_normal_alt2(p: vec3f, op: vec3f) -> vec3f {
    var norms = array(
        vec3f(1.,0.,0.), // pink
        vec3f(-1.,0.,0.), // cyan
        vec3f(0.,1.,0.), // light green
        vec3f(0.,-1.,0.), // magenta
        vec3f(0.,0.,1.), // pastel purple
        vec3f(0.,0.,-1.), // yellow
    );
    var last_dot = 0.;
    var last_norm = vec3f(1.,0.,0.);
    for (var i = 0u; i < 6u; i=i+1u) {
        let new_dot: f32 = dot(normalize(p - op), norms[i]);
        if (abs(new_dot) > abs(last_dot)) { 
            last_norm = norms[i]; 
            last_dot = new_dot;    
        }
    }
    return last_norm;
}

fn march(start: vec3f, angle: vec3f) -> vec4u {
    let walk_limit: f32 = 1500.;
    var step: f32 = 0.;
    var color_index = 0u;
    var found_voxel = vec4u(0u,0u,0u,0u);
    var found: vec4<u32> = vec4(0u,0u,0u,1u);
    loop {
        if (step >= walk_limit) {break;}
        let cur_pos = start + (angle * step);
        if(all(cur_pos > zero) && all(cur_pos < bound)) {
            let voxel = vec3u(round(cur_pos));
            found = textureLoad(model, vec3<u32>(voxel), 0);         
            if(found.r > 0u) {
                color_index = found.r;
                found_voxel = vec4u(voxel, color_index);
                //normal = calc_normal_alt(walk_back, vec3<u32>(voxel));
                break;
            }
        }
        step = step + 1.; 
    }
    return found_voxel;
}

fn min_elm(v: vec3f, e: f32) -> vec3f {
    var smallest = e;
    return vec3f(
        min(v.x, e),
        min(v.y, e),
        min(v.z, e)
    );
}

fn intersection(b: array<vec3f, 2>, p0: vec3f, r: vec3f) -> bool {
    let rdinv = 1. / r;
    let tx1 = (b[0].x - p0.x) * rdinv.x;
    let tx2 = (b[1].x - p0.x) * rdinv.x;

    var tmin = min(tx1, tx2);
    var tmax = max(tx1, tx2);

    let ty1 = (b[0].y - p0.y) * rdinv.y;
    let ty2 = (b[1].y - p0.y) * rdinv.y;

    tmin = max(tmin, min(ty1, ty2));
    tmax = min(tmax, max(ty1, ty2));

    let tz1 = (b[0].z - p0.z) * rdinv.z;
    let tz2 = (b[1].z - p0.z) * rdinv.z;

    tmin = max(tmin, min(tz1, tz2));
    tmax = min(tmax, max(tz1, tz2));

    return tmax >= tmin;
}

fn traverse_mip_map(p0: vec3f, rd: vec3f) -> vec4f {
    // 1. start by traversing the mip map layer using DDA
    // 2. once a voxel is intersection, use AABB intersection to find the child collision
    // 3. repeat 2 for each level till we hit a solid voxel of the highest resolution 
    return traverse(p0, rd);
    // find a point on the line
    // if (found_voxel.w > 0.) {
    //     found_voxel = traverse(found_voxel.xyz, rd, model_mip_1, vec3f(64.,64.,100.));
    //     if (found_voxel.w > 0.) {
    //         return found_voxel;
    //     }
    //     // found_voxel = inter_voxel_children(found_voxel.xyz, p0, rd, model);
    //     // return vec4f(found_voxel.xyz * 2., found_voxel.w);
    // }
    // return vec4f(0.,0.,0.,0.);  
}

fn inter_voxel_children(voxel: vec3f, p0: vec3f, rd: vec3f, given_model: texture_3d<u32>) -> array<vec4f, 8> {
    var inter_tests: array<vec3f, 8> = array(
        voxel.xyz + vec3f(1.,1.,1.),
        voxel.xyz + vec3f(0.,1.,1.),
        voxel.xyz + vec3f(1.,0.,1.),
        voxel.xyz + vec3f(0.,0.,1.),
        voxel.xyz + vec3f(1.,1.,0.),
        voxel.xyz + vec3f(0.,1.,0.),
        voxel.xyz + vec3f(1.,0.,0.),
        voxel.xyz + vec3f(0.,0.,0.)
    );
    var hits_array = array<vec4f,8>(
        vec4f(10000., 10000., 10000., 0.),
        vec4f(10000., 10000., 10000., 0.),
        vec4f(10000., 10000., 10000., 0.),
        vec4f(10000., 10000., 10000., 0.),
        vec4f(10000., 10000., 10000., 0.),
        vec4f(10000., 10000., 10000., 0.),
        vec4f(10000., 10000., 10000., 0.),
        vec4f(10000., 10000., 10000., 0.),
    );
    // aabb test the voxels in this cube
    var closest_inter = vec3f(10000.,10000.,10000.);
    var hits = 0;
    for(var i = 0u; i < 8u; i+=1u) {
        let vox_to_test = inter_tests[i];
        let is_hit = intersection(
            array(vox_to_test, vox_to_test + vec3f(1.,1.,1.)),
            p0,
            rd
        );
        if (is_hit) {
            let v = textureLoad(given_model, vec3<u32>(vox_to_test), 0);
            // return vec4f(vox_to_test, 1.0);
            if v.r > 0u {
                hits_array[hits] = vec4f(vox_to_test, 1.);
                hits += 1;
            }
        }
    }
    return hits_array;
}


fn traverse(p0: vec3f, rd: vec3f ) -> vec4f {
    let po = p0 / 4.;
    var p = floor(po);
    let rdinv = 1.0 / rd;
    let stp = sign(rd);
	let delta = rdinv * stp;
    // start at intersection of ray with initial cell
    var t_max = abs((p + max(stp, vec3f(0.,0.,0.)) - po) * rdinv);
    for (var i = 0; i < 500; i=i+1) {
        
        if (all((p) >= zero) && all((p) < vec3f(32.,32.,50.))) {
            let found = textureLoad(model_mip_2, vec3<u32>(p), 0);
            if(found.r > 0u) {
                // vec4f(p * 4., f32(found.r));
                // hit! traverse the sub blocks to see what else we intersect
                var closest_voxel = vec4f(0.,0.,0., 0.);
                var hit_voxels = inter_voxel_children(p * 2., p0 / 2., rd, model_mip_1);
                for (var j = 0; j < 8; j += 1) {
                    if (hit_voxels[j].w == 0.) { continue; }
                    var inner_voxels = inter_voxel_children(hit_voxels[j].xyz * 2., p0, rd, model);
                    for (var k = 0; k < 8; k += 1) {
                        if (inner_voxels[k].w == 0.) { continue; }
                        if closest_voxel.w == 0. || distance(p0, inner_voxels[k].xyz) < distance(p0, closest_voxel.xyz) {
                            closest_voxel = inner_voxels[k];
                        }
                    }
                }
                if closest_voxel.w > 0. {
                    let v = textureLoad(model, vec3<u32>(closest_voxel.xyz), 0);
                    return vec4f(closest_voxel.xyz, f32(v.r)); 
                }
            }
        }

        let voxelIncr = vec3f(
            f32((t_max.x <= t_max.y) && (t_max.x <= t_max.z)),
            f32((t_max.y <= t_max.x) && (t_max.y <= t_max.z)),
            f32((t_max.z <= t_max.x) && (t_max.z <= t_max.y))
        );
        p += stp * voxelIncr;
        t_max += delta * voxelIncr;
    }  
    return vec4f(0.,0.,0.,0.);  
}

fn traverse_full(p0: vec3f, rd: vec3f ) -> vec4f {
    var p = floor(p0);
    let rdinv = 1.0 / rd;
    let stp = sign(rd);
	let delta = rdinv * stp;
    // start at intersection of ray with initial cell
    var t_max = abs((p + max(stp, vec3f(0.,0.,0.)) - p0) * rdinv);
    for (var i = 0; i < 500; i=i+1) {
        
        if (all((p) > zero) && all((p) < vec3f(128.,128.,200.))) {
            let found = textureLoad(model, vec3<u32>(p), 0);
            if(found.r > 0u) {
                return vec4f(p, f32(i));
            }
        }

        let voxelIncr = vec3f(
            f32((t_max.x <= t_max.y) && (t_max.x <= t_max.z)),
            f32((t_max.y <= t_max.x) && (t_max.y <= t_max.z)),
            f32((t_max.z <= t_max.x) && (t_max.z <= t_max.y))
        );
        p += stp * voxelIncr;
        t_max += delta * voxelIncr;
    }  
    return vec4f(0.,0.,0.,0.);  
}

fn calc_angle(uv: vec2f, angle: vec3f) -> vec3f {
    let centeruv = vec2((uv[0] * 2.) - 1., (uv[1] * 2.) - 1.);
    // uv to pixels
    // calculate angle of pixel based on fov
    let ratio = vec2(
        max(1., material.screen_resolution[1] / material.screen_resolution[0]), 
        max(1., material.screen_resolution[0] / material.screen_resolution[1])
    );
    let ray_angle = normalize(vec3(
        -1.,
        centeruv[0] * material.fov * ratio[1] * -1.,
        centeruv[1] * material.fov * ratio[0] * -1.
    ));
    let rot_mat = mat3x3<f32>(
        vec3(cos(angle.x), -sin(angle.x), 0.),
        vec3(sin(angle.x), cos(angle.x), 0.),
        vec3(0., 0., 1.)
    );
    let rot_angle: vec3<f32> = rot_mat * ray_angle / 2.0;
    return rot_angle;
}

const cube_normals = array(
    vec3f(1.,0.,0.),
    vec3f(-1.,0.,0.),
    vec3f(0.,1.,0.),
    vec3f(0.,-1.,0.),
    vec3f(0.,0.,1.),
    vec3f(0.,0.,-1.),
);

@fragment
fn fragment(mesh: VertexOutput) -> @location(0) vec4<f32> {
    let camera_pos = material.camera_pos;
    let rot_angle: vec3<f32> = calc_angle(mesh.uv, material.camera_angle);
    // walk through the field
    let found_voxel = traverse(camera_pos, normalize(rot_angle));
    //let found_voxel = traverse_full(camera_pos, rot_angle);

    let amb = material.light_color;

    // return vec4f(
    //     f32(found_voxel.w > 0. && found_voxel.w <= 200.),
    //     f32(found_voxel.w > 100. && found_voxel.w <= 300.), 
    //     f32(found_voxel.w > 200. && found_voxel.w <= 200.),
    //     1.
    // );


    if (found_voxel.w > 0.) {

        let color_index = u32(found_voxel.w) - 1u;

        let normal = calc_normal(found_voxel.xyz - rot_angle, vec3u(found_voxel.xyz));
        let found_color = textureLoad(color_palette, vec2<u32>(color_index, 0u), 0);

        let purple = vec4(1.,0.,1.,1.);
        let lit = found_color * ((dot(normal, normalize(material.light)) + 1.) / 2.);
        let norm_rend = vec4(normal, 1.0);

        let dist = (200. - distance(camera_pos, found_voxel.xyz)) / 200.;
        
        return amb + lit;
    }
    //return amb;
    return vec4f(0.,0.,0.,1.);
}

fn printMap(pos: vec2<f32>) -> vec4<f32> {
    let mpos: vec2<u32> = vec2<u32>(
        u32(pos.x * 10.),
        u32(pos.y * 10.)
    );
    return textureLoad(color_palette, mpos, 0);
}