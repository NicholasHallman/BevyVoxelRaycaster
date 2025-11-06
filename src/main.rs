use std::ops::Index;

use dot_vox::*;
use bevy::{
    prelude::*,
    reflect::TypePath,
    render::render_resource::{AsBindGroup, ShaderRef, Extent3d, TextureDimension, TextureFormat},
    sprite::{MaterialMesh2dBundle, Material2d, Material2dPlugin},
    diagnostic::{DiagnosticsStore, FrameTimeDiagnosticsPlugin}
};

const chunk_limit: usize = 128*128*200;

#[derive(Component)]
struct VuePlane;

#[derive(Component)]
struct Counter;

#[derive(Resource, Default)]
struct StartingResolution {
    resolution: Vec2
}

struct LevelLight {
    light: Vec4,
    path: String
}

fn d_to_i(x: usize, y: usize, z: usize, size: Extent3d) -> usize {
    return (z * size.width as usize * size.height as usize) + (y * size.width as usize) + x;
}

fn i_to_d(i: usize, size: Extent3d) -> (usize, usize, usize) {
    let mut idx = i;
    let z = idx / (size.width as usize * size.height as usize);
    idx -= z * size.width as usize * size.height as usize;
    let y = idx / size.height as usize;
    let x = idx % size.width as usize;
    return (x, y ,z);
}

fn mipmap(image_data: Vec<u8>, og_size: Extent3d) -> Image {
    // get the image dimensions and half them
    // iterate through the pixels
    // overwrite empty pixels with solids, leave empty pixels
    let size = Extent3d {
        width: og_size.width / 2,
        height: og_size.height / 2,
        depth_or_array_layers: og_size.depth_or_array_layers / 2,
    };
    let mut i = 0usize;
    let mut new_data = vec![0u8; (size.width * size.height * size.depth_or_array_layers) as usize];
    for v in image_data {
        if v == 0u8 { i += 1; continue; }
        let indexes = i_to_d(i, og_size);
        let new_index = d_to_i(indexes.0 / 2, indexes.1 / 2, indexes.2 / 2, size);
        new_data[new_index] = v;
        i += 1;
    }
    return Image::new_fill(size, TextureDimension::D3, &new_data, TextureFormat::R8Uint);
} 

fn load_level(path: &str) -> (Image, Image) {
    let result = load(path);
    let vox = result.unwrap();
    let colors = vox.palette;
    let offset = Vec3 {
        x: (128 - vox.models[0].size.x) as f32, 
        y: (128 - vox.models[0].size.y) as f32, 
        z: (128 - vox.models[0].size.z) as f32
    };
    let size: Vec3 = Vec3 {
        x: vox.models[0].size.x as f32 + offset.x,
        y: vox.models[0].size.y as f32 + offset.y,
        z: vox.models[0].size.z as f32 + offset.z
    };
    let half_offset = Vec3 {
        x: offset.x / 2.,
        y: offset.x / 2.,
        z: offset.x / 2.,
    };
    println!("model size: {} {} {}", size.x, size.y, size.z);
    let mut space = vec![0u8; chunk_limit];
    let mut found_colors: Vec<dot_vox::Color> = vec!();
    // add all of the voxels to a 3d grid (distance, color)
    // iterate through the grid and find the closest voxel to each cell
    // populate the distance values
    // convert the grid to the space texture
    for voxel in &vox.models[0].voxels {
        let center_voxel = Voxel {
            x: voxel.x + half_offset.x as u8,
            y: voxel.y + half_offset.y as u8,
            z: voxel.z + half_offset.z as u8,
            i: voxel.i
        };
        let pos = d_to_i(
            center_voxel.x as usize,
            center_voxel.y as usize,
            center_voxel.z as usize,
            Extent3d {
                width: 128,
                height: 128,
                depth_or_array_layers: 200
            }
        );
        let color = colors[center_voxel.i as usize];
        if !found_colors.contains(&color) {
            println!("color found: {0}, {1}, {2}, {3}", color.r, color.g, color.b, color.a);
            found_colors.push(color);
        }

        space[pos as usize] = (found_colors.iter().position(|&c| c == color).unwrap() as u8) + 1;
    }

    let color_space = found_colors.iter().fold(vec!(), |mut acc, cur| {
        acc.push(cur.r);
        acc.push(cur.g);
        acc.push(cur.b);
        acc.push(cur.a);
        acc
    });
    println!("color_space: {0}", color_space.iter().fold("".to_string(), |mut acc, cur | { format!("{0}, {1}", acc, cur) }));
    let v_tex = Image::new_fill(
        Extent3d {
            width: 128,
            height: 128,
            depth_or_array_layers: 200
        }, 
        TextureDimension::D3, 
        &space,
        TextureFormat::R8Uint);
    let c_i = Image::new_fill(
        Extent3d {
            width: found_colors.len() as u32,
            height: 1,
            depth_or_array_layers: 1
        },
        TextureDimension::D2,
        &color_space,
        TextureFormat::Rgba8Unorm
    );
    return (v_tex, c_i);

}

fn setup(
    mut commands: Commands,
    mut meshes: ResMut<Assets<Mesh>>,
    windows: Query<& Window>,
    mut materials: ResMut<Assets<CustomMaterial>>,
    mut images: ResMut<Assets<Image>>,
    mut startRes: ResMut<StartingResolution>
) {
    let window = windows.single();
    let size = Vec2 { x: window.resolution.width(), y: window.resolution.height() };
    let mesh = Mesh::from(shape::Quad {
        size: size,
        flip: false, 
    });
    startRes.resolution = size;

    let levels: Vec<LevelLight> = vec!{
        LevelLight {path: "resources/monu1.vox".to_string(), light: Vec4::new(0.001,0.05,0.2,1.0)},
        LevelLight {path: "resources/monu2.vox".to_string(), light: Vec4::new(0.2,0.001,0.05,1.0)},
        LevelLight {path: "resources/monu3.vox".to_string(), light: Vec4::new(0.2,0.05,0.001,1.0)},
        LevelLight {path: "resources/monu4.vox".to_string(), light: Vec4::new(0.05,0.05,0.05,1.0)},
        LevelLight {path: "resources/teapot.vox".to_string(), light: Vec4::new(0.001,0.05,0.2,1.0)}
    };
    let cur_level = &levels[0];
    let level = load_level(&cur_level.path);
    let text_size = level.0.texture_descriptor.size.clone();

    let image_data = level.0.data.to_vec();

    let level_handle = images.add(level.0);
    let color_handle = images.add(level.1);
    let mipmap_1 = mipmap(image_data, text_size);
    let mipmap_2 = mipmap(mipmap_1.data.to_vec(), mipmap_1.texture_descriptor.size.clone());
    let mipmap_handle = images.add(mipmap_1);
    let mipmipmap_handle = images.add(mipmap_2);

    commands.spawn(Camera2dBundle::default());
    commands.spawn((MaterialMesh2dBundle {
        mesh: meshes.add(mesh.into()).into(),
        material: materials.add(CustomMaterial {
            screen_resolution: size,
            camera_pos: Vec3 { x: 0., y: 64., z: 64.},
            camera_angle: Vec3 { x: 0., y: 0., z: 0.},
            light: Vec3 { x: -1., y: 1., z: 1., },
            light_color: cur_level.light,
            fov: 0.5,
            data: level_handle,
            color_data: color_handle,
            mipmap: mipmap_handle,
            mipmipmap: mipmipmap_handle,
        }),
        transform: Transform::from_translation(Vec3::new(0., 0., 0.)),
        ..default()
    }, VuePlane));

    // commands.spawn(NodeBundle { ..default() })
    //     .with_children(|parent| {
    //         parent.spawn((
    //             TextBundle::from_section(
    //                 "FPS: 60",
    //                 TextStyle {
    //                     font_size: 30.0,
    //                     ..default()
    //                 },
    //             )
    //             .with_style(Style {
    //                 margin: UiRect::all(Val::Px(5.)),
    //                 ..default()
    //             }),
    //             // Because this is a distinct label widget and
    //             // not button/list item text, this is necessary
    //             // for accessibility to treat the text accordingly.
    //             Label,
    //             Counter,
    //         ));
    //     });
}

fn render(
    time: Res<Time>,
    windows: Query<& Window>,
    mut material: ResMut<Assets<CustomMaterial>>,
    mut plane: Query<(&mut Transform, &VuePlane)>,
    mut fpsCounter: Query<(&mut Text, &Counter)>,
    mut startRes: ResMut<StartingResolution>,
    diagnostics: Res<DiagnosticsStore>
) {
    let window = windows.single();
    let newRatio = Vec2 {
        x: window.resolution.width() / startRes.resolution.x,
        y: window.resolution.height() / startRes.resolution.y,
    };
    let seconds = time.elapsed_seconds() / 2.;
    let dist = 150.;
    let x_pos = f32::sin(seconds) * dist;
    let y_pos = f32::cos(seconds) * dist;
    let rot = ((seconds + 1.57) % 6.283) - 3.1415;
    for (_, mat) in material.iter_mut() {
        mat.camera_pos = Vec3 { x: x_pos + 64., y: y_pos + 64., z: 64.};
        mat.camera_angle = Vec3 { x: rot, y:0., z: 0. };
        mat.screen_resolution = Vec2 { x: window.resolution.width(), y: window.resolution.height() };
    }
    for (mut transform, _) in plane.iter_mut() {
        transform.scale = Vec3 {x: newRatio.x, y: newRatio.y, z: 1.};
    }
    // for(mut text, _) in fpsCounter.iter_mut() {
    //     if let Some(fps) = diagnostics.get(FrameTimeDiagnosticsPlugin::FRAME_TIME) {
    //         if let Some(value) = fps.smoothed() {
    //             // Update the value of the second section
    //             text.sections[0].value = format!("Frame Time: {value:.2}");
    //         }
    //     }
    // }
}


#[derive(Asset, TypePath, AsBindGroup, Debug, Clone)]
struct CustomMaterial {
    #[uniform(0)]
    screen_resolution: Vec2,
    #[uniform(0)]
    camera_pos: Vec3,
    #[uniform(0)]
    camera_angle: Vec3,
    #[uniform(0)]
    light: Vec3,
    #[uniform(0)]
    light_color: Vec4,
    #[uniform(0)]
    fov: f32,
    #[texture(1, dimension="3d", sample_type ="u_int")]
    #[sampler(2)]
    data: Handle<Image>,
    #[texture(3, dimension="2d")]
    #[sampler(4)]
    color_data: Handle<Image>,
    #[texture(5, dimension="3d", sample_type ="u_int")]
    #[sampler(6)]
    mipmap: Handle<Image>,
    #[texture(7, dimension="3d", sample_type ="u_int")]
    #[sampler(8)]
    mipmipmap: Handle<Image>
}

impl Material2d for CustomMaterial {
    fn fragment_shader() -> ShaderRef {
        "shaders/test.wgsl".into()
    }
}

fn main() {

    App::new()
    .add_plugins((DefaultPlugins, Material2dPlugin::<CustomMaterial>::default()))
    .add_plugins((FrameTimeDiagnosticsPlugin))
    .init_resource::<StartingResolution>()
    .add_systems(Startup, setup)
    .add_systems(Update, render)
    .run(); 
}
 