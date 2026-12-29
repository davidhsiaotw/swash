// Fullscreen pass: draw one triangle big enough to cover the screen, so the fragment shader runs once for every pixel and computes that pixel's ray.
import camera;

/// Corner positions in NDC (Normalized Device Coordinates); the visible screen spans (-1, -1) at the top-left to (1, 1) at the bottom-right.
static const float2 kTriangleCorners[3] = { float2(-1.0, -1.0), float2(3.0, -1.0), float2(-1.0, 3.0) };

/// - `position`: written as the corner's clip/NDC position; the GPU turns it into the pixel's coordinate in pixels before `fsMain` (unused in `fsMain`).
/// - `ndc`: the corner's NDC position again; after blending, it gives this pixel's position in [-1, 1]², from (-1, -1) top-left to (1, 1) bottom-right.
struct VSOutput
{
    float4 position : SV_Position;
    float2 ndc      : TEXCOORD0;
};

/// Runs 3 times, once per corner, and only places the corners: the triangle reaches past the screen so it covers every pixel, and the GPU cuts off the part outside.
[shader("vertex")]
VSOutput vsMain(uint vertexId : SV_VertexID)
{
    float2 corner = kTriangleCorners[vertexId];
    VSOutput output;
    output.position = float4(corner, 0.0, 1.0);
    output.ndc = corner;
    return output;
}

/// Runs once per pixel and builds that pixel's ray: it starts at the camera and passes through this pixel on an imaginary screen 1 unit in front, so the rays spread out from the screen center.
/// For now it only shows the ray direction as a color; ray marching (stepping along the ray to find what it hits) comes in later phases.
/// Known gaps, fixed in Step 5: the camera is stuck at the origin facing -Z, the field of view is fixed at 90°, the window's aspect ratio is ignored, and the image is upside down (the top of the screen points to -Y).
[shader("fragment")]
float4 fsMain(VSOutput input) : SV_Target
{
    float3 rayDir = normalize(float3(input.ndc, -1.0));
    return float4(rayDirToColor(rayDir), 1.0);
}
