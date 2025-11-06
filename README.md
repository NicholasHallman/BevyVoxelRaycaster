# WebGPU Voxel Raycaster

A basic raycaster for visualizing .vox files written in Rust with Bevy.

This raycaster uses a mipmap style octree. Where the shader can skip fixed steps of traversal by reading the higher LOD's first and then checking the more detailed textures.

Currently models have to be smaller than 128x128.

![A level from monument valley ray-casted](cover.png)