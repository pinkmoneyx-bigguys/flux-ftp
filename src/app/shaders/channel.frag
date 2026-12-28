#version 440
// Канал между компьютером и сервером: тонкая линия, по которой бежит волна Flux. Отправка идёт слева
// направо, скачивание — справа налево; положение головы — прогресс, размах волны — скорость.
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float drawn;     // какая часть линии уже проведена
    float dpr;
    float pad;
    vec2 size;       // px
    vec4 baseColor;
    vec4 upColor;
    vec4 downColor;
    vec4 up;         // голова 0..1, размах px, видимость, фаза
    vec4 down;
    vec2 offsets;    // смещение дорожек от середины, px
};

float stroke(float d, float w) {
    float aa = 0.75 / dpr;
    return 1.0 - smoothstep(w * 0.5 - aa, w * 0.5 + aa, d);
}

// Возвращает (яркость линии, яркость свечения)
vec2 lane(vec2 p, vec4 s, float centre, float dir) {
    float x = dir > 0.0 ? p.x : size.x - p.x;
    float head = s.x * size.x;
    float d = head - x;                  // сколько до головы, назад по пути
    if (s.z <= 0.001 || d < 0.0 || x < 0.0) return vec2(0.0);
    float k = 0.085;
    float env = (1.0 - exp(-d / 22.0)) * exp(-d / 240.0) * smoothstep(0.0, 40.0, x);
    float a = s.y * env;
    float arg = d * k + s.w;
    float y = centre + a * sin(arg);
    float slope = a * k * cos(arg);
    float dist = abs(p.y - y) / sqrt(1.0 + slope * slope);
    // след бледнеет к началу пути; по нему бегут светлые пакеты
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

    // основа: проведённая часть сплошная, дальше — редкий пунктир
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
