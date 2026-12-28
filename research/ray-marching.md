# Ray Marching and Sphere Tracing: Iterative Rendering for Implicit Surfaces and Volumetric Media

## Abstract

Ray marching is an iterative rendering technique in computer graphics that evaluates a 3D scene by stepping along a ray cast from a virtual camera through each screen pixel. Unlike classical ray tracing, which relies on analytical ray-primitive intersection equations over explicit polygon meshes, ray marching samples spatial properties—such as density or distance—at discrete intervals along the ray. This study outlines the mathematical foundations and physical intuitions of fixed-step ray marching, Signed Distance Field (SDF) sphere tracing, and volumetric integration. Furthermore, it briefly compares ray marching with traditional ray tracing to illustrate their complementary roles in modern hybrid rendering pipelines.

## Core Formulas

### 1. Parametric Ray Equation

Both ray marching and ray tracing originate from a camera at position $\mathbf{o} \in \mathbb{R}^3$, casting a ray in a normalized direction $\mathbf{d} \in \mathbb{R}^3$ ($\Vert{}\mathbf{d}\Vert{}_2 = 1$). Any point $\mathbf{p}(t)$ along the ray at distance $t \ge 0$ is defined as:

$$
\mathbf{p}(t) = \mathbf{o} + t\mathbf{d}
$$

### 2. Fixed-Step Ray Marching

In basic volumetric or heightfield marching, the ray advances by a constant step size $\Delta t > 0$:

$$
t_{n+1} = t_n + \Delta t
$$

At each step $n$, the algorithm evaluates a spatial field (e.g., density $\sigma(\mathbf{p}(t_n))$) or checks for surface penetration.

> **Intuition:** Instead of jumping directly to an intersection, the ray walks forward like a dotted line, taking equal-sized steps of length $\Delta t$ and asking at every point: *"Have I hit anything or entered a cloud yet?"*

### 3. Sphere Tracing (SDF-Based Dynamic Ray Marching)

To avoid missing thin geometry while accelerating traversal through empty space, sphere tracing utilizes a Signed Distance Function $f: \mathbb{R}^3 \to \mathbb{R}$, which returns the shortest Euclidean distance from a point to the nearest surface (positive outside, negative inside). Assuming $f$ satisfies the 1-Lipschitz condition $\vert{}f(\mathbf{x}) - f(\mathbf{y})\vert{} \le \Vert{}\mathbf{x} - \mathbf{y}\Vert{}_2$, the ray safely advances by:

$$
t_{n+1} = t_n + f(\mathbf{p}(t_n))
$$

Iteration terminates when $\vert{}f(\mathbf{p}(t_n))\vert{} < \epsilon$ (surface hit, where $\epsilon$ is a small threshold) or $t_n > t_{\text{max}}$ (ray miss).

> **Intuition:** The 1-Lipschitz condition is a **"no-tunneling" safety guarantee**: moving $1$ meter in any direction can reduce your distance to the nearest wall by *at most* $1$ meter. Therefore, if the SDF reports $5$ meters to the nearest object, a sphere of radius $5$ meters around you is guaranteed to be completely empty. The ray can safely leap $5$ meters forward without ever accidentally stepping through a thin wall, shrinking its steps automatically until it gets within a tiny tolerance $\epsilon$ of the surface.

### 4. Surface Normal Estimation

Because implicit surfaces lack explicit vertex normals, the surface normal $\mathbf{n}$ at an intersection point $\mathbf{p}$ is approximated using the normalized gradient of the SDF via central finite differences with a small offset $h$:

$$
\mathbf{n} \approx \frac{\nabla f(\mathbf{p})}{\Vert{}\nabla f(\mathbf{p})\Vert{}_2}, \quad \nabla f(\mathbf{p}) \approx \begin{bmatrix} f(\mathbf{p} + h\mathbf{e}_x) - f(\mathbf{p} - h\mathbf{e}_x) \\ f(\mathbf{p} + h\mathbf{e}_y) - f(\mathbf{p} - h\mathbf{e}_y) \\ f(\mathbf{p} + h\mathbf{e}_z) - f(\mathbf{p} - h\mathbf{e}_z) \end{bmatrix}
$$

> **Intuition:**
>
> * **What Each Axis Difference Represents:** Along any single axis (e.g., $X$), the difference $f(\mathbf{p} + h\mathbf{e}_x) - f(\mathbf{p} - h\mathbf{e}_x)$ measures *which way* and *how directly* the surface faces that axis.
>
>   * **Sign ($+$ or $-$):** A positive value means the $+x$ side is open air while the $-x$ side is inside the object, so the surface faces $+x$ (and vice versa).
>
>   * **Magnitude ($0$ to $2h$):** Because of the 1-Lipschitz condition, the difference between two points $2h$ apart cannot exceed $2h$. A magnitude of $2h$ means the surface directly faces the axis (perpendicular to it); $0$ means the surface runs parallel to the axis; intermediate values indicate an angled surface.
>
> * **Why the 3D Gradient Is the Normal (Even on Curved Surfaces):** At a sufficiently small offset $h$, any smooth curved surface locally flattens into a **tangent plane** (just as the curved Earth looks flat beneath your feet). Moving *along* this tangent plane keeps the SDF value constant at $0$ (zero slope), while the direction of steepest ascent—the 3D gradient $\nabla f$—points strictly perpendicular ($90^\circ$) to the tangent plane. By definition, a vector perpendicular to the tangent plane is the surface normal.

### 5. Volumetric Rendering Equation (Absorption-Emission Model)

For participating media such as clouds, fog, or medical CT data, the accumulated radiance $I$ along a ray segment $[t_{\text{near}}, t_{\text{far}}]$ is approximated by numerically integrating the radiative transfer equation:

$$
I = \int_{t_{\text{near}}}^{t_{\text{far}}} T(t)\,\sigma(\mathbf{p}(t))\,L(\mathbf{p}(t), -\mathbf{d})\,dt
$$

where $\sigma(\mathbf{p}(t))$ is the extinction/density coefficient, $L$ is the scattered or emitted radiance, and $T(t)$ is the transmittance representing the fraction of light surviving from $t_{\text{near}}$ to $t$:

$$
T(t) = \exp\left(-\int_{t_{\text{near}}}^{t} \sigma(\mathbf{p}(s))\,ds\right)
$$

> **Intuition:** Imagine slicing a cloud into countless wafer-thin layers from front to back (stopping immediately if the ray hits a solid opaque object, since fog *behind* an object is hidden). The integral simply sums up the light contributed by every slice:
>
> * $\sigma$: How thick/dense is this slice? (Empty air has $\sigma = 0$ and contributes nothing.)
>
> * $L$: How bright is this slice itself (from glowing or scattering sunlight)?
>
> * $T(t)$: What percentage ($0$ to $1$) of this slice's light actually survives through all the dense fog *in front of it* to reach the camera? As the ray marches deeper, $T(t)$ decays toward $0$, meaning deep layers are occluded by the foreground fog.

> **Derivation of Transmittance $T(t)$ (Beer-Lambert Law):**
>
> 1. **Multiplicative Attenuation:** Light passing through a medium loses a fixed *fraction* of its remaining intensity per layer rather than a fixed amount (unlike linear subtraction, which could drop below $0$). If a thin slice blocks a fraction $\sigma \Delta s$ of incoming light, the surviving fraction is $(1 - \sigma \Delta s)$.
>
> 2. **Continuous Limit Yields $e$:** Dividing a uniform medium of length $t$ into $n$ slices of thickness $\Delta s = t/n$ and multiplying their survival fractions together gives $(1 - \frac{\sigma t}{n})^n$. Taking the continuous limit as the slices become infinitely thin ($n \to \infty$) naturally produces the exponential function (analogous to continuous negative compounding):
>
>    $$
>    T(t) = \lim_{n \to \infty} \left(1 - \frac{\sigma t}{n}\right)^n = e^{-\sigma t}
>    $$
>
> 3. **Heterogeneous Media (Integral in the Exponent):** When density $\sigma(\mathbf{p}(s))$ varies along the ray, the total transmittance is the product of each slice's exponential decay. Using the exponent law $e^{-a} \cdot e^{-b} = e^{-(a+b)}$, multiplying infinitely many slices simplifies into summing (integrating) the optical depth inside the exponent:
>
>    $$
>    \prod_{i} e^{-\sigma(\mathbf{p}(s_i))\,\Delta s} = \exp\left(-\sum_{i} \sigma(\mathbf{p}(s_i))\,\Delta s\right) \xrightarrow{\Delta s \to 0} \exp\left(-\int_{t_{\text{near}}}^{t} \sigma(\mathbf{p}(s))\,ds\right)
>    $$

## Concept Explanation

### Mechanism of Ray Marching

Ray marching solves the visibility problem by incrementally advancing a point along a viewing ray and querying the scene at each sample location.

* **Fixed-Step Marching:** Simple to implement and essential for heterogeneous volumes (like clouds or smoke) where light interacts continuously with the medium. However, choosing $\Delta t$ involves a strict trade-off: a small $\Delta t$ incurs high computational cost, whereas a large $\Delta t$ can cause rays to step completely over thin surfaces (tunneling artifacts), preventing root-finding refinements like bisection from triggering.

* **Sphere Tracing (SDF):** By querying an SDF at each step, the algorithm determines the largest guaranteed empty sphere centered at $\mathbf{p}(t_n)$. The ray takes large leaps across open space and automatically shrinks its step size as it approaches a surface. This enables crisp rendering of complex procedural geometry, fractals, and smooth Constructive Solid Geometry (CSG) operations without storing any polygon meshes.

### Brief Comparison with Ray Tracing

While both techniques shoot rays from 2D screen pixels into a 3D world and share the same physically based shading models once a surface is hit, they differ fundamentally in how they represent geometry and resolve intersections:

| Feature | Ray Tracing | Ray Marching | 
| ----- | ----- | ----- | 
| **Scene Representation** | Explicit geometry (triangle meshes, parametric primitives). | Implicit functions (SDFs) or continuous volumetric fields (3D textures/voxels). | 
| **Intersection Method** | Analytical equation solving, accelerated by spatial hierarchies like Bounding Volume Hierarchies (BVH). | Iterative stepping along the ray (fixed-step or distance-aided sphere tracing). | 
| **Primary Strengths** | Hard surfaces, sharp reflections/refractions, global illumination on detailed polygon models. | Volumetric media (clouds, fog, medical scans), fractals, smooth blending, and screen-space effects (e.g., SSR). | 
| **Hardware Acceleration** | Dedicated GPU hardware (e.g., RT Cores for BVH traversal and ray-triangle tests). | Primarily executed via general-purpose Compute Shaders or Fragment Shaders. | 

In modern real-time graphics (such as AAA game engines), the two approaches are not mutually exclusive. Hybrid rendering pipelines frequently combine rasterization, hardware-accelerated ray tracing for hard-surface reflections and shadows, and ray marching for volumetric fog, clouds, and screen-space approximations.

## References

1. **Hart, J. C.** (1996). *Sphere tracing: A geometric method for the antialiased ray tracing of implicit surfaces*. The Visual Computer, 12(10), 527–545.

2. **Levoy, M.** (1988). *Display of surfaces from volume data*. IEEE Computer Graphics and Applications, 8(3), 29–37.

3. **Whitted, T.** (1980). *An improved illumination model for shaded display*. Communications of the ACM, 23(6), 343–349.

4. **Pharr, M., Jakob, W., & Humphreys, G.** (2023). *Physically Based Rendering: From Theory to Implementation* (4th ed.). MIT Press.

5. **Quilez, I.** (2008). *Rendering Worlds with Two Triangles with raytrace on the GPU in 4096 bytes*. NVScene.
