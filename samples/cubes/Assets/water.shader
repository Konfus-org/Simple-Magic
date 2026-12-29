// Water with small waves over a floor. It is lit as each other surface, so the sky and the sun are on it.
material {
    name : water,
    parameters : [
        { type : float4, name : color },
        { type : float, name : roughness },
        { type : float, name : speed },
        { type : float, name : height },
        { type : sampler2d, name : floor }
    ],
    requires : [ uv0 ],
    shadingModel : lit
}

fragment {
    // The slope of a few waves that go in different directions.
    vec2 slope(vec2 at, float time) {
        vec2 sum = vec2(0.0);
        vec2 direction = vec2(1.0, 0.3);
        float size = 9.0;
        for (int i = 0; i < 4; i++) {
            sum += direction * cos(dot(at, direction) * size + time * (1.0 + 0.4 * float(i)));
            direction = vec2(-direction.y, direction.x) * 0.8 + direction * 0.5;
            size *= 1.7;
        }
        return sum;
    }

    void material(inout MaterialInputs material) {
        vec2 waves = slope(getUV0() * 4.0, getUserTime().x * materialParams.speed) * materialParams.height;
        material.normal = normalize(vec3(-waves, 1.0));
        prepareMaterial(material);
        // The waves bend the light, so the floor moves with them.
        vec3 floor = texture(materialParams_floor, getUV0() * 3.0 + waves * 0.1).rgb;
        material.baseColor.rgb = mix(floor * materialParams.color.rgb, materialParams.color.rgb, materialParams.color.a);
        material.roughness = materialParams.roughness;
        material.reflectance = 0.6;
    }
}
