/// Metal Shading Language source, compiled at runtime so the engine builds
/// without the offline Metal compiler (which needs full Xcode).
let shaderSource = """
#include <metal_stdlib>
using namespace metal;

struct Vertex { float3 position; float3 normal; float2 uv; };

struct Frame {
    float4x4 viewProjection;
    float4 cameraPosition;
    float4 lightDirection;
    float4 lightColor;     // w: shininess
    float4 ambientColor;
    float4 fogColor;       // w: density (exp² fog per world unit)
};

struct Draw {
    float4x4 model;
    float4x4 normalMatrix;
    float4 color;
    float4 params;         // x: lit, y: specular
};

struct VertexOut {
    float4 position [[position]];
    float3 worldPosition;
    float3 normal;
    float2 uv;
};

vertex VertexOut sand_vertex(uint vid [[vertex_id]],
                             const device Vertex *vertices [[buffer(0)]],
                             constant Frame &frame [[buffer(1)]],
                             constant Draw &draw [[buffer(2)]]) {
    Vertex v = vertices[vid];
    float4 world = draw.model * float4(v.position, 1);
    VertexOut out;
    out.position = frame.viewProjection * world;
    out.worldPosition = world.xyz;
    out.normal = (draw.normalMatrix * float4(v.normal, 0)).xyz;
    out.uv = v.uv;
    return out;
}

fragment float4 sand_fragment(VertexOut in [[stage_in]],
                              constant Frame &frame [[buffer(1)]],
                              constant Draw &draw [[buffer(2)]],
                              texture2d<float> texture [[texture(0)]],
                              sampler textureSampler [[sampler(0)]]) {
    // Premultiplied alpha throughout: textures arrive premultiplied.
    float4 color = float4(draw.color.rgb * draw.color.a, draw.color.a) * texture.sample(textureSampler, in.uv);
    if (color.a < 0.004) { discard_fragment(); }
    if (draw.params.x > 0.5) {
        float3 n = normalize(in.normal);
        float3 l = normalize(-frame.lightDirection.xyz);
        float3 v = normalize(frame.cameraPosition.xyz - in.worldPosition);
        if (dot(n, v) < 0) { n = -n; }  // two-sided lighting
        float diffuse = max(dot(n, l), 0.0);
        float fill = 0.25 * max(dot(n, -l), 0.0);  // soft bounce from the opposite side
        float3 h = normalize(l + v);
        float specular = pow(max(dot(n, h), 0.0), frame.lightColor.w) * draw.params.y;
        color.rgb = color.rgb * (frame.ambientColor.rgb + frame.lightColor.rgb * (diffuse + fill))
                  + specular * color.a * frame.lightColor.rgb;
    }
    if (frame.fogColor.w > 0) {
        float d = distance(frame.cameraPosition.xyz, in.worldPosition) * frame.fogColor.w;
        float fog = 1.0 - exp(-d * d);
        color.rgb = mix(color.rgb, frame.fogColor.rgb * color.a, fog);
    }
    return color;
}
"""
