# WebGPU Voxel Raycaster

A basic raycaster for visualizing .vox files written in Rust with Bevy.

This raycaster uses a mipmap style octree. Where the shader can skip fixed steps of traversal by reading the higher LOS's first and then checking the more detailed textures.

Currently models have to be smaller than 128x128.