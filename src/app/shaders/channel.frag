#version 440
// The channel between the computer and the server: a thin line with the wave of Flux running along it. Uploads
// go left to right, downloads right to left; the head shows the progress, the swing of the wave the speed.
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float drawn;     // how much of the line is drawn
    float dpr;
    float pad;
    vec2 size;       // px
    vec4 baseColor;
    vec4 upColor;
    vec4 downColor;
    vec4 up;         // head 0..1, swing px, visibility, phase
    vec4 down;
    vec2 offsets;    // offsets of the lanes from the middle, px
};

float stroke(float d, float w) {
    float aa = 0.75 / dpr;
    return 1.0 - smoothstep(w * 0.5 - aa, w * 0.5 + aa, d);
}

// Returns (brightness of the line, brightness of the glow)
vec2 lane(vec2 p, vec4 s, float centre, float dir) {
    float x = dir > 0.0 ? p.x : size.x - p.x;
    float head = s.x * size.x;
    float d = head - x;                  // distance to the head, back along the way
    if (s.z <= 0.001 || d < 0.0 || x < 0.0) return vec2(0.0);
    float k = 0.085;
    float env = (1.0 - exp(-d / 22.0)) * exp(-d / 240.0) * smoothstep(0.0, 40.0, x);
    float a = s.y * env;
    float arg = d * k + s.w;
    float y = centre + a * sin(arg);
    float slope = a * k * cos(arg);
    float dist = abs(p.y - y) / sqrt(1.0 + slope * slope);
    // the trail fades towards the start; light packets run along it
    float fade = mix(0.34, 1.0, exp(-d / 260.0));
    float packet = pow(0.5 + 0.5 * sin(d * 0.045 + s.w * 0.53), 12.0) * smoothstep(0.0, 60.0, d);
    float line = stroke(dist, 2.0) * min(1.0, fade + packet * 0.55);
    float glow = exp(-dist * dist / 22.0) * 0.13 * exp(-d / 150.0);
    return vec2(line, glow) * s.z;
}

void main() {
    vec2 p = qt_TexCoord0 * size;
    float mid = size.y * 0.5;
    vec4 c = vec4(0.0);

    // the base: the drawn part is solid, a sparse dotted line goes on from there
    float lit = max(up.z, down.z);
    float front = drawn * size.x;
    float solid = stroke(abs(p.y - mid), 1.0) * step(p.x, front);
    float dots = stroke(length(vec2(mod(p.x, 9.0) - 4.5, p.y - mid)), 1.6) * step(front, p.x);
    c = baseColor * (solid * (1.0 - 0.55 * lit * step(0.5, abs(offsets.x) + abs(offsets.y))) + dots * 0.55);

    vec2 u = lane(p, up, mid + offsets.x, 1.0);
    vec2 v = lane(p, down, mid + offsets.y, -1.0);
    c = mix(c, vec4(upColor.rgb, 1.0), u.x) + vec4(upColor.rgb, 1.0) * u.y;
    c = mix(c, vec4(downColor.rgb, 1.0), v.x) + vec4(downColor.rgb, 1.0) * v.y;
    fragColor = c * qt_Opacity;
}
