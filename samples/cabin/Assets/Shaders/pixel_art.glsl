// The colour of the nearest pixel of a picture, for one that is drawn pixel by pixel. Far away it is smooth.
vec4 pixel_of(sampler2D map, vec2 uv) {
    vec2 size = vec2(textureSize(map, 0));
    return textureGrad(map, (floor(uv * size) + 0.5) / size, dFdx(uv), dFdy(uv));
}
