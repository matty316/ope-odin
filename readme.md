# ope

a very midwestern rendering framework

## about

ope is a 3D rendering framework. it supports multiple graphics APIs. currently OpenGL 3.3, OpenGL 4.6 and Metal (soon to be Vulkan too). 

i'm buidling this to learn and improve my graphic programming knowledge so probably don't use this to make a triple A game just yet.

## dependencies

sdl3 (plus libc++ and vulkanSDK for vulkan)

...that's it i think. install sld3 and libc++ with a package manager and get the vulkanSDK from [https://vulkan.lunarg.com/sdk/home](https://vulkan.lunarg.com/sdk/home)

## how to use

see `main.odin` in `demo/` for an example of how to use ope.

## run demo

```
cd demo
odin run .
```
