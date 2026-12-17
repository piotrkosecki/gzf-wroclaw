// Local integration experiment. Inputs are GZF: Wrocław's existing assets.
// Map data © OpenStreetMap contributors (ODbL). No Godot runtime needed.
use integra_render::*;
use serde_json::Value;
use std::{
    collections::{BTreeMap, BTreeSet},
    fs,
    path::Path,
    time::Instant,
};
type V = [f32; 3];
const W: u32 = 1920;
const H: u32 = 1080;
fn u(b: &[u8], i: usize) -> usize {
    u32::from_le_bytes(b[i..i + 4].try_into().unwrap()) as usize
}
fn f(b: &[u8], i: usize) -> f32 {
    let n = f32::from_le_bytes(b[i..i + 4].try_into().unwrap());
    assert!(n.is_finite());
    n
}
fn vec3(b: &[u8], i: usize) -> V {
    [f(b, i), f(b, i + 4), f(b, i + 8)]
}
fn placement([x, y, z]: V) -> MeshInstance {
    MeshInstance {
        transform: [
            [1., 0., 0., 0.],
            [0., 1., 0., 0.],
            [0., 0., 1., 0.],
            [x, y, z, 1.],
        ],
        color: [1., 1., 1., 0.],
    }
}
struct Piece {
    mesh: MeshId,
    pos: [MeshInstance; 1],
    tris: usize,
}
fn vehicle(r: &mut Renderer, base: &Path, maps: SurfaceMapsId) -> Option<Vec<Piece>> {
    let bytes = fs::read(base.join("assets/models/car.glb")).unwrap();
    let car = integra_model::parse_glb(&bytes)
        .map_err(|e| println!("car.glb parse error {e}"))
        .ok()?;
    println!(
        "car.glb primitives={} materials={} images={}",
        car.primitives.len(),
        car.materials.len(),
        car.images.len()
    );
    let mut parts = vec![];
    assert_eq!(car.primitives.len(), 72);
    for range in [0..44, 44..51, 51..58, 58..65, 65..72] {
        let mut vs = vec![];
        let mut ix = vec![];
        let mut lo = [f32::INFINITY; 3];
        let mut hi = [f32::NEG_INFINITY; 3];
        for p in &car.primitives[range] {
            let mat = &car.materials[p.material];
            let [red, green, blue, alpha] = mat.base_color;
            let col = [red, green, blue];
            let offset = vs.len() as u32;
            for (j, point) in p.positions.iter().enumerate() {
                let xyz = point.to_array();
                for a in 0..3 {
                    lo[a] = lo[a].min(xyz[a]);
                    hi[a] = hi[a].max(xyz[a]);
                }
                let normal = p
                    .normals
                    .as_ref()
                    .map(|ns| ns[j].to_array())
                    .unwrap_or([0., 1., 0.]);
                let mut vert = MeshVertex::new(xyz, normal, col);
                vert.params = [mat.metallic, mat.roughness, 60.];
                vert.occlusion = alpha;
                vs.push(vert);
            }
            ix.extend(p.indices.iter().map(|i| i + offset));
        }
        println!("car triangles={} min={lo:?} max={hi:?}", ix.len() / 3);
        parts.push(Piece {
            mesh: r.upload_textured_mesh(&vs, &ix, maps).unwrap(),
            pos: [placement([-111.0, 4.24 - lo[1], 0.0])],
            tris: ix.len() / 3,
        });
    }
    Some(parts)
}
fn capture(
    shot_id: &str,
    cut: bool,
    r: &mut Renderer,
    meshes: &[MeshBatch],
    eye: V,
    target: V,
    fov: f32,
    time: f32,
) -> Vec<u8> {
    let camera = Camera {
        eye,
        target,
        fov_y: fov.to_radians(),
        near: 0.1,
        far: 2800.,
        up: Camera::UP,
    };

    let mut lighting = Lighting::daylight(match shot_id {
        "kamienice" | "muzeum" | "panorama" => [-0.74, 0.435, 0.51],
        "kredka" => [0.64, 0.37, -0.68],
        "pociag" => [-0.82, 0.39, 0.4],
        _ => [-0.57, 0.435, -0.68],
    });
    lighting.shadow_distance = 272.;
    lighting.sky.clouds.coverage = 0.255;
    lighting.sky.clouds.size = 785.;
    lighting.sky.clouds.altitude = 1320.;
    lighting.sky.clouds.shadows = 0.52;
    lighting.grade.vignette = 0.16;
    lighting.grade.bloom = 0.055;
    lighting.grade.exposure -= 0.13;
    lighting.grade.contrast = 1.30;
    lighting.grade.saturation = 1.19;
    lighting.grade.temperature = -0.017;
    lighting.fog.haze *= 0.93;
    lighting.fog.density *= 0.62;

    lighting.ambient_occlusion = 1.0;
    lighting.occlusion_radius = 1.15;
    let mut frame = Frame {
        camera,
        meshes,
        models: &[],
        boxes: &[],
        spheres: &[],
        box_sets: &[],
        blades: Blades::NONE,
        particles: &[],
        guides: Guides::NONE,
        effects: Effects::NONE,
        vfx: Vfx::NONE,
        lighting,
        time,
        wind: [1.8, 0.45],
        ui: None,
        outlines: false,
        lens: Lens::PLAY,
        weather: Weather::NONE,
        speed: Speed::NONE,
        engulf: Engulf::NONE,
        slow: Slow::NONE,
        impacts: [ImpactPulse::NONE; 2],
        edge: EdgePulse::NONE,
        handover: Handover::NONE,
        clearing: Clearing::NONE,
        tags: Tags::NONE,
    };
    if cut {
        frame.lens.exposure = Exposure::OFF;
        r.draw(&frame).expect("prime");
        frame.lens = Lens::PLAY;
    }
    r.draw(&frame).expect("draw");
    let rgba = r.read_image().expect("read");
    assert_eq!(rgba.len(), (W * H * 4) as usize);
    rgba
}
type Maps = BTreeMap<String, SurfaceMapsId>;
fn textures(r: &mut Renderer, root: &Path) -> Maps {
    let mut list = Maps::new();
    let mut add = |name: &str, paths: [String; 3]| {
        let decode = |i: usize| {
            integra_model::gltf::decode_image(
                &fs::read(root.join("assets").join(&paths[i])).unwrap(),
            )
            .expect("surface image")
        };
        let albedo = decode(0);
        let count = (albedo.width * albedo.height) as usize;
        let normal = if paths[1].is_empty() {
            [128, 128, 255, 255].repeat(count)
        } else {
            decode(1).rgba
        };
        let mut orm = if paths[2].is_empty() {
            [255, 255, 0, 0].repeat(count)
        } else {
            decode(2).rgba
        };
        for texel in orm.chunks_exact_mut(4) {
            let q = texel[0];
            texel.copy_from_slice(&[q, q, 0, 0]);
        }
        let maps = integra_model::Textures {
            width: albedo.width,
            height: albedo.height,
            base_color: albedo.rgba,
            normal,
            orm,
        };
        let sid = r
            .upload_surface_maps(&Prepared::new(Some(maps), None))
            .expect("PBR");
        println!("maps {name} {}x{}", albedo.width, albedo.height);
        list.insert(name.into(), sid);
    };
    for (name, file) in [
        ("asphalt", "asphalt_02"),
        ("paving", "cobblestone_floor_08"),
        ("roof", "roof_tiles_14"),
    ] {
        add(
            name,
            ["Diffuse", "nor_gl", "Rough"].map(|channel| format!("materials/{file}_{channel}.jpg")),
        );
    }
    for kind in ["granite", "plaster", "concrete", "brick"] {
        for size in ["1k", "2k"] {
            add(
                &format!("{kind}{size}"),
                ["color", "normal", "rough"]
                    .map(|c| format!("neighborhoods/{kind}_{c}_{size}.jpg")),
            );
        }
    }
    for name in ["rynek", "ostrow"] {
        add(
            name,
            [
                format!("materials/{name}.png"),
                String::new(),
                String::new(),
            ],
        );
    }
    add(
        "gravel",
        [
            "neighborhoods/gravel_color_1k.jpg".into(),
            String::new(),
            String::new(),
        ],
    );

    list
}
fn bindings(r: &mut Renderer, maps: &Maps, shot: &Value) -> Maps {
    let mut result = Maps::new();
    let get = |key: &str| {
        let name = match key {
            "granite" | "brick" | "concrete" | "plaster" => {
                format!("{}{}", key, shot["materials"][key].as_str().unwrap_or("1k"))
            }
            _ => key.to_owned(),
        };
        maps[&name]
    };
    for (id, p, q) in [
        ("other", "asphalt", "granite"),
        ("road", "asphalt", "granite"),
        ("roof", "roof", "granite"),
        ("paving", "paving", "granite"),
        ("ground", "gravel", "granite"),
        ("masonry", "brick", "ostrow"),
        ("historic", "plaster", "rynek"),
        ("plain", "plaster", "ostrow"),
        ("modern", "concrete", "ostrow"),
    ] {
        result.insert(id.to_string(), r.gzf_bind(get(p), get(q)));
    }
    result
}
fn mesh_piece(
    r: &mut Renderer,
    vs: &[MeshVertex],
    ix: &[u32],
    mat: SurfaceMapsId,
    anchor: V,
    alpha: f32,
    casts: bool,
) -> Piece {
    let mut obj = placement(anchor);
    obj.color = [if casts { 1. } else { 0. }, 1., 1., alpha];
    Piece {
        mesh: r.upload_textured_mesh(vs, ix, mat).unwrap(),
        pos: [obj],
        tris: ix.len() / 3,
    }
}
#[derive(Default)]
struct Layer {
    vs: Vec<MeshVertex>,
    ix: Vec<u32>,
}
fn terrain(
    r: &mut Renderer,
    dir: &Path,
    t: &Value,
    maps: &Maps,
    ground: bool,
    windows: bool,
) -> Vec<Piece> {
    let b = fs::read(dir.join(t["id"].as_str().unwrap()).join("low.wmesh")).unwrap();
    let (n, m) = (u(&b, 4), u(&b, 8));
    assert_eq!(12 + 32 * n + 4 * m, b.len());
    let origin: V = serde_json::from_value(t["center"].clone()).unwrap();
    let mut groups = BTreeMap::<(i32, i32, usize), Layer>::new();
    for tri in 0..m / 3 {
        let idx = [2, 1, 0].map(|j| u(&b, 12 + n * 32 + 4 * (tri * 3 + j)));
        let uv = 12 + n * 24 + 8 * idx[0];
        let k = (f(&b, uv) * 8.) as usize;
        let v = (f(&b, uv + 4) * 16.) as usize;
        let xyz = vec3(&b, 12 + 12 * idx[0]);
        let ny = f(&b, 12 + n * 12 + 12 * idx[0] + 4);
        let which = match k {
            0 if v != 15 && ny > 0.85 => 5,
            1 if v < 11 && ny > 0.85 => 6,
            2 => 1,
            3 if ny > 0.85 => 7,
            5 => 3,
            6 if ny > 0.85 => 8,
            7 if v == 5 || v == 14 => 1,
            _ => 4,
        };
        let mut bays = [0.; 4];
        if windows && k == 4 {
            let points = idx.map(|j| vec3(&b, 12 + 12 * j));
            let (mut lo, mut hi) = (points[0], points[0]);
            for p in points {
                if (p[0], p[2]) < (lo[0], lo[2]) {
                    lo = p
                }
                if (p[0], p[2]) > (hi[0], hi[2]) {
                    hi = p
                }
            }
            let width = (hi[0] - lo[0]).hypot(hi[2] - lo[2]);
            let height = points.iter().map(|p| p[1]).fold(0., f32::max) - 4.24;
            if width > 2.32 && height > 2.68 {
                bays = [
                    lo[0],
                    lo[2],
                    (width / 2.95).round() / width,
                    (height / 3.24).round() / height,
                ];
            }
        }
        let bin = if which == 4 || which == 3 { 96. } else { 200. };
        let group = groups
            .entry((
                (xyz[0] / bin).floor() as i32,
                (xyz[2] / bin).floor() as i32,
                which,
            ))
            .or_default();
        for i in idx {
            let uv = 12 + n * 24 + 8 * i;
            let mut vert = MeshVertex::new(
                vec3(&b, 12 + 12 * i),
                vec3(&b, 12 + 12 * n + 12 * i),
                [1.; 3],
            );
            vert.params = [f(&b, uv), f(&b, uv + 4), if ground { 1. } else { 0. }];
            if k == 4 {
                let v = vert.position;
                vert.color = [
                    (v[0] - bays[0]).hypot(v[2] - bays[1]) * bays[2],
                    (v[1] - 4.24) * bays[3],
                    bays[3],
                ];
            }
            match which {
                5 => {
                    vert.params = [0., 0.55, 0.];
                    vert.color = [0.35, 0.327, 0.277];
                }
                6 => {
                    vert.params = [0., 0.04, 0.96];
                    vert.color = [0.145, 0.235, 0.076];
                }
                7 => {
                    vert.params = [-1., 0., 0.];
                    vert.color = [0.455, 0.408, 0.353];
                }
                8 => {
                    vert.params = [2.6, 0., 0.];
                    vert.color = [0.038, 0.104, 0.099];
                }
                _ => {}
            }
            group.ix.push(group.vs.len() as u32);
            group.vs.push(vert);
        }
    }
    groups
        .into_iter()
        .map(|((_, _, kind), l)| {
            if kind < 5 {
                let name = ["ground", "road", "paving", "roof", "other"][kind];
                mesh_piece(r, &l.vs, &l.ix, maps[name], origin, 1., true)
            } else {
                let shading = if kind == 8 {
                    Shading::Water
                } else {
                    Shading::Ground
                };
                Piece {
                    mesh: r.upload_mesh(&l.vs, &l.ix, shading),
                    pos: [placement(origin)],
                    tris: l.ix.len() / 3,
                }
            }
        })
        .collect()
}
fn facade(r: &mut Renderer, out: &Path, row: &Value, maps: &Maps) -> Piece {
    let id = row["id"].as_str().unwrap();
    let b = fs::read(out.join(format!("geometry/{id}.dat"))).unwrap();
    let n = u(&b, 0);
    assert_eq!(b.len(), 4 + 56 * n);
    let style = row["style"].as_u64().unwrap() as i32;
    let kind = match style {
        0 | 18 => "historic",
        4 | 5 => "modern",
        6 => "masonry",
        _ => "plain",
    };
    let center: [f32; 2] = serde_json::from_value(row["center"].clone()).unwrap();
    let mut vs = Vec::with_capacity(n * 2);
    let mut ix = Vec::with_capacity(n * 2);
    for i in 0..n {
        let c = 4 + 40 * n + 16 * i;
        let uv = 4 + 24 * n + 8 * i;
        let mut vert = MeshVertex::new(
            vec3(&b, 4 + 12 * i),
            vec3(&b, 4 + 12 * n + 12 * i),
            vec3(&b, c),
        );
        vert.params = [f(&b, uv), f(&b, uv + 4), 10. + style as f32];
        vert.occlusion = f(&b, uv + 8 * n);
        vert.sway = f(&b, uv + 8 * n + 4);
        vs.push(vert);
    }
    for k in (0..n as u32).step_by(3) {
        ix.extend_from_slice(&[k, k + 2, k + 1, k, k + 1, k + 2]);
    }
    mesh_piece(
        r,
        &vs,
        &ix,
        maps[kind],
        [center[0], 0., center[1]],
        f(&b, 4 + 40 * n + 12),
        row.get("solid").is_some(),
    )
}
fn object(r: &mut Renderer, out: &Path, mat: SurfaceMapsId, name: &str) -> Piece {
    let b = fs::read(out.join(format!("{name}.bin"))).unwrap();
    let water = name == "fountain";
    let vs: Vec<_> = b
        .chunks_exact(if water { 48 } else { 36 })
        .map(|p| {
            let mut vertex = MeshVertex::new(
                vec3(p, 0),
                vec3(p, 12),
                if water { [f(p, 36); 3] } else { vec3(p, 24) },
            );
            if water {
                vertex.params = [f(p, 28), f(p, 32), f(p, 24)];
                vertex.occlusion = f(p, 40);
                vertex.sway = f(p, 44);
            } else {
                vertex.params = [0., 0., 80.];
            }
            vertex
        })
        .collect();
    let ix: Vec<_> = (0..vs.len() as u32).collect();
    mesh_piece(r, &vs, &ix, mat, [0.; 3], 1., water)
}
use std::io::Write;
use std::process::{Command, Stdio};
fn place_car(car: &mut [Piece], pose: &Value) {
    let matrix: [[f32; 4]; 4] = serde_json::from_value(pose[3].clone()).unwrap();
    let (sin, cos) = (pose[4].as_f64().unwrap() as f32).sin_cos();
    let wheels = [
        [-0.7412811, 0.353886, -1.43442],
        [0.7407144, 0.347601, -1.43442],
        [0.7407144, 0.347601, 1.24594],
        [-0.7412811, 0.353886, 1.24594],
    ];
    car[0].pos[0].transform = matrix;
    for (wheel, [_, py, pz]) in car[1..].iter_mut().zip(wheels) {
        let mut m = matrix;
        for i in 0..3 {
            m[1][i] = cos * matrix[1][i] + sin * matrix[2][i];
            m[2][i] = cos * matrix[2][i] - sin * matrix[1][i];
            m[3][i] += py * (matrix[1][i] - m[1][i]) + pz * (matrix[2][i] - m[2][i]);
        }
        wheel.pos[0].transform = m;
    }
}
fn main() {
    let args: Vec<_> = std::env::args().collect();
    let root = Path::new(&args[1]);
    let out = Path::new(&args[2]);
    let mode = &args[3];
    let load = |path: &Path| -> Value { serde_json::from_slice(&fs::read(path).unwrap()).unwrap() };
    let cuts = load(&out.join("cameras.json"));
    let dir = root.join("assets/city-clean");
    let m = load(&dir.join("manifest.json"));
    let all: BTreeMap<_, _> = m["tiles"]
        .as_array()
        .unwrap()
        .iter()
        .map(|t| (t["id"].as_str().unwrap().to_string(), t))
        .collect();
    let settings = Settings {
        shadow_resolution: 4096,
        shadow_distance: 272.,
        cascades: 4,
        msaa: true,
        image_samples: 1,
        shadows: true,
        shadow_stagger: false,
        shadow_cache: true,
        packed_vertices: false,
        occlusion_culling: true,
        contact_shadows: true,
        ambient_occlusion: true,
        auto_exposure: true,
        bloom: true,
        cloud_reuse: false,
        texture_size: 2048,
        ..Default::default()
    };
    let mut r = pollster::block_on(Renderer::headless(W, H, settings)).unwrap();
    println!(
        "adapter={} backend={:?} tier={:?}",
        r.adapter_name(),
        r.backend(),
        r.tier()
    );

    let mats = textures(&mut r, root);
    let snapshots = load(&out.join("scene.json"));
    let sample = bindings(&mut r, &mats, &snapshots[0]);
    let mut car = vehicle(&mut r, root, sample["other"]).unwrap();
    r.capture_errors();
    println!("SETTINGS {:?}", r.settings());
    let detail = load(&root.join("data/processed/quest-neighborhoods.json"));
    let rows: BTreeMap<_, _> = detail["buildings"]
        .as_array()
        .unwrap()
        .iter()
        .map(|t| (t["id"].as_str().unwrap(), t))
        .collect();
    let trees = load(&out.join("trees.json"));
    let lods = crowns(&mut r, out);
    let mut cache = BTreeMap::<String, Vec<Piece>>::new();
    let start = Instant::now();
    for (shot, info) in cuts
        .as_array()
        .unwrap()
        .iter()
        .zip(snapshots.as_array().unwrap())
    {
        let id = shot["id"].as_str().unwrap();
        assert_eq!(id, info["shot"]);
        if args.len() > 4 && !args[4..].iter().any(|a| a == id) {
            continue;
        }
        let poses = shot["poses"].as_array().unwrap();
        let maps = bindings(&mut r, &mats, info);
        let ground = info["materials"].get("granite").is_some();
        // Separate cache keys prevent a wall layout from leaking across a cut.
        let windows = matches!(
            id,
            "centrum" | "hala-targowa" | "hala" | "kredka" | "pociag"
        );
        let prefix = format!("{}{}:", u8::from(ground), u8::from(windows));
        let want: BTreeSet<_> =
            serde_json::from_value::<BTreeSet<String>>(info["tiles"].clone()).unwrap();
        cache.retain(|key, pieces| {
            if want.contains(key.split_once(':').unwrap().1) && key.starts_with(&prefix) {
                true
            } else {
                for p in pieces {
                    r.remove_mesh(p.mesh);
                }
                false
            }
        });
        for tile in want {
            let key = format!("{prefix}{tile}");
            if cache.contains_key(&key) {
                continue;
            }
            let pieces = terrain(&mut r, &dir, all[&tile], &maps, ground, windows);
            cache.insert(key, pieces);
        }
        let probes = relight(&mut r, info, &rows, poses);
        let mut detail = Vec::new();
        for key in info["active"].as_array().unwrap() {
            detail.push(facade(&mut r, out, rows[key.as_str().unwrap()], &maps));
        }
        if matches!(id, "centrum" | "rynek" | "kamienice" | "krzeslo") {
            detail.push(object(&mut r, out, maps["other"], "fountain"));
        }
        if id == "dworzec" {
            detail.push(object(&mut r, out, maps["other"], "station"));
        }
        if id == "renoma" {
            detail.push(object(&mut r, out, maps["other"], "renoma"));
        }
        println!(
            "{} buildings, {} facade triangles",
            detail.len(),
            detail.iter().map(|p| p.tris).sum::<usize>()
        );
        let mut held: Vec<_> = cache
            .values()
            .flatten()
            .chain(detail.iter())
            .map(|p| r.upload_mesh_instances(p.mesh, &p.pos))
            .collect();
        held.extend(grove(
            &mut r,
            &lods,
            &trees[id],
            serde_json::from_value(poses[poses.len() / 2][0].clone()).unwrap(),
        ));
        let now = Instant::now();
        println!(
            "{} {:.2}s {} tiles, {} triangles, {:.1} MB",
            id,
            start.elapsed().as_secs_f32(),
            cache.len(),
            cache.values().flatten().map(|p| p.tris).sum::<usize>(),
            r.gpu_memory().part(GpuUse::Meshes).buffer_bytes as f32 / 1e6
        );
        let path = out.join(format!("clips/{id}.mkv"));
        let mut ff = if mode == "record" {
            Some(
                Command::new("ffmpeg")
                    .args([
                        "-nostdin",
                        "-v",
                        "error",
                        "-y",
                        "-f",
                        "rawvideo",
                        "-pix_fmt",
                        "rgba",
                        "-s",
                        "1920x1080",
                        "-framerate",
                        "60",
                        "-i",
                        "pipe:0",
                        "-vf",
                        "scale=in_range=pc:out_range=tv:out_color_matrix=bt709,format=yuv420p",
                        "-c:v",
                        "libx264",
                        "-crf",
                        "13",
                        "-preset",
                        "veryfast",
                        "-threads",
                        "5",
                        "-colorspace",
                        "bt709",
                        "-color_trc",
                        "bt709",
                        "-color_primaries",
                        "bt709",
                    ])
                    .arg(&path)
                    .stdin(Stdio::piped())
                    .spawn()
                    .unwrap(),
            )
        } else {
            None
        };
        for (i, p) in poses.iter().enumerate() {
            if mode == "proof" && i != poses.len() / 2 {
                continue;
            }
            if mode == "bench" && i >= 30 {
                break;
            }
            let v = |index: usize| -> V { serde_json::from_value(p[index].clone()).unwrap() };
            let carset = if id == "auto" {
                place_car(&mut car, p);
                &car[..]
            } else {
                &car[0..0]
            };
            let batches: Vec<_> = held
                .iter()
                .copied()
                .map(MeshBatch::Retained)
                .chain(carset.iter().map(|p| MeshBatch::Transient {
                    mesh: p.mesh,
                    instances: &p.pos,
                }))
                .collect();
            let rgba = capture(
                id,
                i == 0 || mode == "proof",
                &mut r,
                &batches,
                v(0),
                v(1),
                p[2].as_f64().unwrap() as f32,
                (shot["start"].as_u64().unwrap() as usize + i) as f32 / 60.,
            );
            if i == 0 || i == 12 || i == poses.len() / 2 || i + 1 == poses.len() {
                println!(
                    "CHECK {id} i={i} batches={} passes={:?} cull={:?}",
                    batches.len(),
                    r.frame_stats().passes,
                    r.cull_stats()
                );
                println!("LIGHT {:?}", r.probe_stats());
                let errs = r.take_errors();
                assert!(errs.is_empty(), "{errs:?}");
            }
            if let Some(child) = ff.as_mut() {
                child.stdin.as_mut().unwrap().write_all(&rgba).unwrap();
            } else if mode == "proof" {
                fs::write(out.join(format!("proof/{id}.rgba")), rgba).unwrap();
            }
            if i % 60 == 59 {
                println!(
                    "{id} {}/{}, {:.1} fps",
                    i + 1,
                    poses.len(),
                    (i + 1) as f32 / now.elapsed().as_secs_f32()
                );
            }
        }
        if let Some(mut child) = ff.take() {
            drop(child.stdin.take());
            assert!(child.wait().unwrap().success());
        }
        if let Some(id) = probes {
            r.remove_probes(id);
        }
        for h in held {
            r.remove_mesh_instances(h);
        }
        for p in detail {
            r.remove_mesh(p.mesh);
        }
        for m in maps.values() {
            r.remove_surface_maps(*m);
        }
        println!("DONE {id} {:.3}s", now.elapsed().as_secs_f32());
    }
}

// Bake nearby urban light transport from the same world-space wall segments as the facade exporter.
struct Wall {
    x: f32,
    z: f32,
    dx: f32,
    dz: f32,
    lo: f32,
    hi: f32,
}
struct Block {
    walls: Vec<Wall>,
}
impl bake::Surroundings for Block {
    fn height(&self, _: f32, _: f32) -> f32 {
        4.24
    }
    fn albedo(&self, _: f32, _: f32) -> V {
        [0.255, 0.235, 0.21]
    }
    fn water(&self, _: f32, _: f32) -> Option<f32> {
        None
    }
    fn meet(&self, solid: u32, org: V, dir: V) -> Option<(f32, V)> {
        let w = &self.walls[solid as usize];
        let axis = dir[0] * w.dz - dir[2] * w.dx;
        if axis.abs() < 1e-6 {
            return None;
        }
        let a = w.x - org[0];
        let b = w.z - org[2];
        let t = (a * w.dz - b * w.dx) / axis;
        let s = (a * dir[2] - b * dir[0]) / axis;
        let y = org[1] + dir[1] * t;
        if !(0.0..=1.0).contains(&s) || t <= 0. || y < w.lo || y > w.hi {
            return None;
        }
        let mag = -axis.signum() / (w.dx * w.dx + w.dz * w.dz).sqrt();
        Some((t, [w.dz * mag, 0., -w.dx * mag]))
    }
}
fn relight(
    r: &mut Renderer,
    info: &Value,
    rows: &BTreeMap<&str, &Value>,
    poses: &[Value],
) -> Option<ProbesId> {
    let mid = &poses[poses.len() / 2];
    let eye: V = serde_json::from_value(mid[0].clone()).unwrap();
    let at: V = serde_json::from_value(mid[1].clone()).unwrap();
    let delta = [at[0] - eye[0], at[2] - eye[2]];
    let len = delta[0].hypot(delta[1]).max(0.01);
    let focus = (len * 0.68).min(50.);
    let x = eye[0] + delta[0] / len * focus;
    let z = eye[2] + delta[1] / len * focus;
    let mut walls = Vec::new();
    let mut solids = Vec::new();
    for key in info["active"].as_array().unwrap() {
        let obj = rows[key.as_str().unwrap()];
        let color = obj["color"]
            .as_str()
            .unwrap_or("#c7bca9")
            .trim_start_matches('#');
        let albedo = std::array::from_fn(|i| {
            (u8::from_str_radix(&color[i * 2..i * 2 + 2], 16).unwrap_or(180) as f32 / 255.)
                .powf(2.2)
                * 0.68
        });
        for v in obj["walls"].as_array().unwrap() {
            let q = |i: usize| v[i].as_f64().unwrap() as f32;
            let (ax, az, bx, bz) = (q(0), q(1), q(2), q(3));
            let (lo, hi) = (q(4), q(5).max(q(6)));
            if ax.min(bx) > x + 86.
                || ax.max(bx) < x - 86.
                || az.min(bz) > z + 86.
                || az.max(bz) < z - 86.
                || hi <= lo
            {
                continue;
            }
            walls.push(Wall {
                x: ax,
                z: az,
                dx: bx - ax,
                dz: bz - az,
                lo,
                hi,
            });
            solids.push(bake::Solid {
                min: [ax.min(bx) - 0.02, lo, az.min(bz) - 0.02],
                max: [ax.max(bx) + 0.02, hi, az.max(bz) + 0.02],
                albedo,
                exact: true,
                gone: false,
            });
        }
    }
    if walls.is_empty() {
        return None;
    }
    let block = Block { walls };
    let ground = bake::Heights {
        origin: [x - 160., z - 160.],
        cell: 2.,
        nx: 161,
        nz: 161,
    };
    let mut tracer = bake::Tracer::new(solids, vec![], vec![], ground, |_, _| 4.24, 0.);
    let center = ProbeSet::cell_of([x, 4.24, z]);
    let mut cells = Vec::new();
    let mut fills = Vec::new();
    for dz in -17..=17 {
        for dx in -17..=17 {
            if dx * dx + dz * dz > 289 {
                continue;
            }
            for y in 2..=13 {
                let cell = [center[0] + dx, y, center[2] + dz];
                if y == 2 {
                    fills.push(cell)
                } else {
                    cells.push(cell)
                }
            }
        }
    }
    let mut probes = bake::Probing::new(cells, fills, vec![]);
    assert!(probes.step(&mut tracer, &block, u64::MAX));
    let handle = r.add_probes(probes.finish());
    println!("BAKE {} walls {:?}", block.walls.len(), r.probe_stats());
    Some(handle)
}

fn crowns(r: &mut Renderer, out: &Path) -> Vec<Lods> {
    use integra_props as props;
    let recipe = props::Recipe::from_json(&fs::read_to_string(out.join("linden.json")).unwrap())
        .expect("trees");
    [8502, 15772, 34435]
        .into_iter()
        .map(|seed| {
            let mut levels = vec![];
            for (detail, until) in [
                (props::Detail::Full, 54.),
                (props::Detail::Far, 136.),
                (props::Detail::Distant, 580.),
            ] {
                let tree = props::build(&recipe, seed, detail);
                let mut ids = vec![];
                println!("CROWN {seed} {detail:?} {} triangles", tree.triangles());
                for part in tree.parts {
                    let shading = match part.shading {
                        props::Shading::Bark => Shading::Bark,
                        props::Shading::Foliage => Shading::Foliage,
                        _ => Shading::Plain,
                    };
                    let vs = part
                        .vertices
                        .iter()
                        .map(|v| MeshVertex {
                            position: v.position,
                            normal: v.normal,
                            color: v.color,
                            occlusion: v.occlusion,
                            sway: v.sway,
                            params: v.params,
                        })
                        .collect::<Vec<_>>();
                    ids.push(r.upload_mesh(&vs, &part.indices, shading));
                }
                levels.push(Level::new(ids, until));
            }
            Lods::new(levels)
        })
        .collect()
}
fn grove(r: &mut Renderer, lods: &[Lods], points: &Value, eye: V) -> Vec<MeshInstancesId> {
    let mut groups = vec![vec![]; lods.len()];
    for p in points.as_array().unwrap() {
        let [x, z, scale, seed]: [f32; 4] = serde_json::from_value(p.clone()).unwrap();
        let mut inst = placement([x, 4.15, z]);
        let (s, c) = (seed * 2.39996).sin_cos();
        inst.transform[0] = [c * scale, 0., s * scale, 0.];
        inst.transform[1] = [0., scale, 0., 0.];
        inst.transform[2] = [-s * scale, 0., c * scale, 0.];
        let f = (seed * 0.017).sin();
        inst.color = [0.89 + 0.12 * f, 0.9 - 0.09 * f, 0.76, 0.];
        // Keep unique crowns in the foreground. Batch the backdrop together.
        let variant = if (x - eye[0]).hypot(z - eye[2]) > 95. {
            0
        } else {
            seed as usize % lods.len()
        };
        groups[variant].push(inst);
    }
    groups
        .into_iter()
        .zip(lods)
        .filter(|(g, _)| !g.is_empty())
        .map(|(g, l)| r.upload_lod_instances(l, &g))
        .collect()
}
