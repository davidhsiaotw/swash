// Camera helpers. In Step 5 this module builds each pixel's ray from the camera's position and orientation; for now it only holds a debug color helper.
module camera;

/// Turns a ray direction (each component -1..1) into a visible color (each 0..1): straight ahead (-Z) is olive (0.5, 0.5, 0), up (+Y) is light green (0.5, 1, 0.5), right (+X) is pink (1, 0.5, 0.5).
public float3 rayDirToColor(float3 rayDir)
{
    return rayDir * 0.5 + 0.5;
}
