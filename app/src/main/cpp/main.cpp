// marPhysics 1 — an original VR physics sandbox.
//   Android / Meta Quest: OpenXR + GLES3 (built by Gradle)
//   Windows / SteamVR:    OpenXR + desktop OpenGL (built by pc/build.sh or pc/CMakeLists.txt)
// Everything here is custom: renderer, voxel font, and the "marPhysics 1" rigid-body engine.

#if defined(MARPHYS_HOST_TEST)
#include "host_stubs.h"
#elif defined(_WIN32)
#define WIN32_LEAN_AND_MEAN
#define NOMINMAX
#include <windows.h>
#include <unknwn.h>
#include <GL/gl.h>
#include <GL/glext.h>
#include <cstdio>
#define XR_USE_PLATFORM_WIN32
#define XR_USE_GRAPHICS_API_OPENGL
#define XR_NO_PROTOTYPES  // no openxr_loader.dll: we talk to the active runtime directly (see loadRuntime)
#include <openxr/openxr.h>
#include <openxr/openxr_platform.h>
#include <openxr/openxr_loader_negotiation.h>
#include <string>
#define MP_XR_FUNCS(X) X(xrCreateInstance) X(xrDestroyInstance) X(xrGetSystem) X(xrCreateSession) X(xrDestroySession) \
    X(xrEnumerateReferenceSpaces) X(xrCreateReferenceSpace) X(xrEnumerateViewConfigurationViews) X(xrEnumerateSwapchainFormats) \
    X(xrCreateSwapchain) X(xrEnumerateSwapchainImages) X(xrCreateActionSet) X(xrStringToPath) X(xrCreateAction) \
    X(xrSuggestInteractionProfileBindings) X(xrCreateActionSpace) X(xrAttachSessionActionSets) X(xrPollEvent) X(xrBeginSession) \
    X(xrEndSession) X(xrRequestExitSession) X(xrLocateSpace) X(xrSyncActions) X(xrGetActionStateFloat) X(xrGetActionStateVector2f) \
    X(xrGetActionStateBoolean) X(xrWaitFrame) X(xrBeginFrame) X(xrEndFrame) X(xrLocateViews) X(xrAcquireSwapchainImage) \
    X(xrWaitSwapchainImage) X(xrReleaseSwapchainImage)
#define MP_XR_DECL(n) static PFN_##n n = nullptr;
static PFN_xrGetInstanceProcAddr xrGetInstanceProcAddr = nullptr;
MP_XR_FUNCS(MP_XR_DECL)
static FILE* g_log = nullptr;
#define LOG(...) do { if (!g_log) g_log = fopen("marPhysics1.log", "w"); if (g_log) { fprintf(g_log, __VA_ARGS__); fputc('\n', g_log); fflush(g_log); } } while (0)
// Desktop GL entry points beyond 1.1, loaded at startup with wglGetProcAddress.
#define MP_GL_FUNCS(X) \
    X(PFNGLGENVERTEXARRAYSPROC, glGenVertexArrays) X(PFNGLBINDVERTEXARRAYPROC, glBindVertexArray) \
    X(PFNGLGENBUFFERSPROC, glGenBuffers) X(PFNGLBINDBUFFERPROC, glBindBuffer) X(PFNGLBUFFERDATAPROC, glBufferData) \
    X(PFNGLENABLEVERTEXATTRIBARRAYPROC, glEnableVertexAttribArray) X(PFNGLVERTEXATTRIBPOINTERPROC, glVertexAttribPointer) \
    X(PFNGLCREATESHADERPROC, glCreateShader) X(PFNGLSHADERSOURCEPROC, glShaderSource) X(PFNGLCOMPILESHADERPROC, glCompileShader) \
    X(PFNGLGETSHADERIVPROC, glGetShaderiv) X(PFNGLGETSHADERINFOLOGPROC, glGetShaderInfoLog) \
    X(PFNGLCREATEPROGRAMPROC, glCreateProgram) X(PFNGLATTACHSHADERPROC, glAttachShader) X(PFNGLLINKPROGRAMPROC, glLinkProgram) \
    X(PFNGLGETUNIFORMLOCATIONPROC, glGetUniformLocation) X(PFNGLUSEPROGRAMPROC, glUseProgram) \
    X(PFNGLUNIFORMMATRIX4FVPROC, glUniformMatrix4fv) X(PFNGLUNIFORMMATRIX3FVPROC, glUniformMatrix3fv) \
    X(PFNGLUNIFORM3FPROC, glUniform3f) X(PFNGLUNIFORM1FPROC, glUniform1f) X(PFNGLUNIFORM4FPROC, glUniform4f) \
    X(PFNGLGENFRAMEBUFFERSPROC, glGenFramebuffers) X(PFNGLBINDFRAMEBUFFERPROC, glBindFramebuffer) \
    X(PFNGLFRAMEBUFFERTEXTURE2DPROC, glFramebufferTexture2D) X(PFNGLFRAMEBUFFERRENDERBUFFERPROC, glFramebufferRenderbuffer) \
    X(PFNGLGENRENDERBUFFERSPROC, glGenRenderbuffers) X(PFNGLBINDRENDERBUFFERPROC, glBindRenderbuffer) \
    X(PFNGLRENDERBUFFERSTORAGEPROC, glRenderbufferStorage) X(PFNGLBLITFRAMEBUFFERPROC, glBlitFramebuffer)
#define MP_DECL(T, n) static T n = nullptr;
MP_GL_FUNCS(MP_DECL)
static bool loadGL() {
    bool ok = true;
#define MP_LOAD(T, n) n = (T)wglGetProcAddress(#n); if (!n) { LOG("missing GL function %s", #n); ok = false; }
    MP_GL_FUNCS(MP_LOAD)
    return ok;
}
#else
#include <android/log.h>
#include <android_native_app_glue.h>
#include <EGL/egl.h>
#include <GLES3/gl3.h>
#include <jni.h>
#define XR_USE_PLATFORM_ANDROID
#define XR_USE_GRAPHICS_API_OPENGL_ES
#include <openxr/openxr.h>
#include <openxr/openxr_platform.h>
#endif

#include <algorithm>
#include <cmath>
#include <cstring>
#include <string>
#include <vector>
#include <unordered_map>
#include <cstdint>

#ifndef LOG
#define LOG(...) __android_log_print(ANDROID_LOG_INFO, "marPhysics", __VA_ARGS__)
#endif
#define XRC(x) do { XrResult r_ = (x); if (XR_FAILED(r_)) LOG("XR fail %d at %s:%d", (int)r_, __FILE__, __LINE__); } while (0)

static const float PI = 3.14159265f;

// ============================================================ math
struct V3 {
    float x = 0, y = 0, z = 0;
    V3() {}
    V3(float a, float b, float c) : x(a), y(b), z(c) {}
    V3 operator+(V3 o) const { return {x + o.x, y + o.y, z + o.z}; }
    V3 operator-(V3 o) const { return {x - o.x, y - o.y, z - o.z}; }
    V3 operator*(float s) const { return {x * s, y * s, z * s}; }
    V3 operator/(float s) const { return {x / s, y / s, z / s}; }
    V3 operator-() const { return {-x, -y, -z}; }
    V3& operator+=(V3 o) { x += o.x; y += o.y; z += o.z; return *this; }
    V3& operator-=(V3 o) { x -= o.x; y -= o.y; z -= o.z; return *this; }
};
static inline float dot(V3 a, V3 b) { return a.x * b.x + a.y * b.y + a.z * b.z; }
static inline V3 cross(V3 a, V3 b) { return {a.y * b.z - a.z * b.y, a.z * b.x - a.x * b.z, a.x * b.y - a.y * b.x}; }
static inline float len(V3 a) { return sqrtf(dot(a, a)); }
static inline V3 norm(V3 a) { float l = len(a); return l > 1e-8f ? a / l : V3(0, 0, 0); }
static inline V3 mulc(V3 a, V3 b) { return {a.x * b.x, a.y * b.y, a.z * b.z}; }
static inline V3 lerp(V3 a, V3 b, float t) { return a + (b - a) * t; }
static inline float clampf(float v, float a, float b) { return v < a ? a : (v > b ? b : v); }
static inline float smooth(float t) { t = clampf(t, 0, 1); return t * t * (3 - 2 * t); }

struct Q { float x = 0, y = 0, z = 0, w = 1; };
static inline Q qmul(Q a, Q b) {
    return {a.w * b.x + a.x * b.w + a.y * b.z - a.z * b.y,
            a.w * b.y - a.x * b.z + a.y * b.w + a.z * b.x,
            a.w * b.z + a.x * b.y - a.y * b.x + a.z * b.w,
            a.w * b.w - a.x * b.x - a.y * b.y - a.z * b.z};
}
static inline Q conj(Q q) { return {-q.x, -q.y, -q.z, q.w}; }
static inline V3 qrot(Q q, V3 v) {
    V3 u(q.x, q.y, q.z);
    V3 t = cross(u, v) * 2.f;
    return v + t * q.w + cross(u, t);
}
static inline Q qaxis(V3 axis, float ang) {
    V3 a = norm(axis); float s = sinf(ang * 0.5f);
    return {a.x * s, a.y * s, a.z * s, cosf(ang * 0.5f)};
}
static inline Q qnorm(Q q) {
    float l = sqrtf(q.x * q.x + q.y * q.y + q.z * q.z + q.w * q.w);
    if (l < 1e-8f) return Q();
    return {q.x / l, q.y / l, q.z / l, q.w / l};
}
static inline V3 qToRotVec(Q q) {
    if (q.w < 0) q = {-q.x, -q.y, -q.z, -q.w};
    float s = sqrtf(q.x * q.x + q.y * q.y + q.z * q.z);
    if (s < 1e-6f) return V3(q.x, q.y, q.z) * 2.f;
    float ang = 2.f * atan2f(s, q.w);
    return V3(q.x, q.y, q.z) * (ang / s);
}
static inline float yawOf(Q q) { V3 f = qrot(q, V3(0, 0, -1)); return atan2f(-f.x, -f.z); }
static inline V3 rotY(float yaw, V3 v) { float c = cosf(yaw), s = sinf(yaw); return {v.x * c + v.z * s, v.y, -v.x * s + v.z * c}; }

struct M4 { float m[16]; };
static M4 mmul(const M4& a, const M4& b) {
    M4 c;
    for (int col = 0; col < 4; col++)
        for (int row = 0; row < 4; row++) {
            float s = 0;
            for (int k = 0; k < 4; k++) s += a.m[k * 4 + row] * b.m[col * 4 + k];
            c.m[col * 4 + row] = s;
        }
    return c;
}
static void rotCols(Q q, float r[9]) {  // r[col*3+row]
    float x = q.x, y = q.y, z = q.z, w = q.w;
    r[0] = 1 - 2 * (y * y + z * z); r[1] = 2 * (x * y + z * w); r[2] = 2 * (x * z - y * w);
    r[3] = 2 * (x * y - z * w); r[4] = 1 - 2 * (x * x + z * z); r[5] = 2 * (y * z + x * w);
    r[6] = 2 * (x * z + y * w); r[7] = 2 * (y * z - x * w); r[8] = 1 - 2 * (x * x + y * y);
}
static M4 trs(V3 p, Q q, V3 s) {
    float r[9]; rotCols(q, r);
    M4 M;
    M.m[0] = r[0] * s.x; M.m[1] = r[1] * s.x; M.m[2] = r[2] * s.x; M.m[3] = 0;
    M.m[4] = r[3] * s.y; M.m[5] = r[4] * s.y; M.m[6] = r[5] * s.y; M.m[7] = 0;
    M.m[8] = r[6] * s.z; M.m[9] = r[7] * s.z; M.m[10] = r[8] * s.z; M.m[11] = 0;
    M.m[12] = p.x; M.m[13] = p.y; M.m[14] = p.z; M.m[15] = 1;
    return M;
}
static M4 viewFrom(V3 p, Q q) { Q c = conj(q); return trs(qrot(c, -p), c, V3(1, 1, 1)); }
static M4 projFov(const XrFovf& f, float n, float fa) {
    float l = tanf(f.angleLeft), r = tanf(f.angleRight), u = tanf(f.angleUp), d = tanf(f.angleDown);
    float w = r - l, h = u - d;
    M4 M; memset(M.m, 0, sizeof(M.m));
    M.m[0] = 2 / w; M.m[8] = (r + l) / w;
    M.m[5] = 2 / h; M.m[9] = (u + d) / h;
    M.m[10] = -(fa + n) / (fa - n); M.m[14] = -2 * fa * n / (fa - n);
    M.m[11] = -1;
    return M;
}

// ============================================================ meshes & renderer
struct Mesh {
    GLuint vao = 0, vbo = 0; int count = 0;
#ifdef MARPHYS_HOST_TEST
    std::vector<float> host;  // kept only by the headless test build (software renderer)
#endif
};
static Mesh makeMesh(const std::vector<float>& d) {
    Mesh m; m.count = (int)d.size() / 6;
#ifdef MARPHYS_HOST_TEST
    m.host = d;
#endif
    glGenVertexArrays(1, &m.vao); glBindVertexArray(m.vao);
    glGenBuffers(1, &m.vbo); glBindBuffer(GL_ARRAY_BUFFER, m.vbo);
    glBufferData(GL_ARRAY_BUFFER, d.size() * 4, d.data(), GL_STATIC_DRAW);
    glEnableVertexAttribArray(0); glVertexAttribPointer(0, 3, GL_FLOAT, GL_FALSE, 24, (void*)0);
    glEnableVertexAttribArray(1); glVertexAttribPointer(1, 3, GL_FLOAT, GL_FALSE, 24, (void*)12);
    glBindVertexArray(0);
    return m;
}
static void pushV(std::vector<float>& d, V3 p, V3 n) { d.insert(d.end(), {p.x, p.y, p.z, n.x, n.y, n.z}); }
static Mesh buildCube() {
    std::vector<float> d;
    V3 N[6] = {{1, 0, 0}, {-1, 0, 0}, {0, 1, 0}, {0, -1, 0}, {0, 0, 1}, {0, 0, -1}};
    for (auto n : N) {
        V3 u = fabsf(n.y) > 0.5f ? V3(1, 0, 0) : V3(0, 1, 0);
        V3 v = cross(n, u);
        V3 c = n * 0.5f, a = c - u * 0.5f - v * 0.5f, b = c + u * 0.5f - v * 0.5f, e = c + u * 0.5f + v * 0.5f, f = c - u * 0.5f + v * 0.5f;
        pushV(d, a, n); pushV(d, b, n); pushV(d, e, n);
        pushV(d, a, n); pushV(d, e, n); pushV(d, f, n);
    }
    return makeMesh(d);
}
static Mesh buildCylinder(int seg) {  // axis Y, radius 0.5, height 1
    std::vector<float> d;
    for (int i = 0; i < seg; i++) {
        float a0 = 2 * PI * i / seg, a1 = 2 * PI * (i + 1) / seg;
        V3 p0(cosf(a0) * 0.5f, 0, sinf(a0) * 0.5f), p1(cosf(a1) * 0.5f, 0, sinf(a1) * 0.5f);
        V3 n0 = norm(p0), n1 = norm(p1);
        V3 t(0, 0.5f, 0);
        pushV(d, p0 - t, n0); pushV(d, p1 - t, n1); pushV(d, p1 + t, n1);
        pushV(d, p0 - t, n0); pushV(d, p1 + t, n1); pushV(d, p0 + t, n0);
        pushV(d, t, V3(0, 1, 0)); pushV(d, p0 + t, V3(0, 1, 0)); pushV(d, p1 + t, V3(0, 1, 0));
        pushV(d, -t, V3(0, -1, 0)); pushV(d, p1 - t, V3(0, -1, 0)); pushV(d, p0 - t, V3(0, -1, 0));
    }
    return makeMesh(d);
}
static Mesh buildSphere(int sl, int st) {
    std::vector<float> d;
    auto P = [&](int i, int j) {
        float th = PI * j / st, ph = 2 * PI * i / sl;
        return V3(sinf(th) * cosf(ph), cosf(th), sinf(th) * sinf(ph));
    };
    for (int j = 0; j < st; j++)
        for (int i = 0; i < sl; i++) {
            V3 a = P(i, j), b = P(i + 1, j), c = P(i + 1, j + 1), e = P(i, j + 1);
            pushV(d, a * 0.5f, a); pushV(d, b * 0.5f, b); pushV(d, c * 0.5f, c);
            pushV(d, a * 0.5f, a); pushV(d, c * 0.5f, c); pushV(d, e * 0.5f, e);
        }
    return makeMesh(d);
}
static Mesh buildDisc(int seg) {
    std::vector<float> d;
    for (int i = 0; i < seg; i++) {
        float a0 = 2 * PI * i / seg, a1 = 2 * PI * (i + 1) / seg;
        pushV(d, V3(0, 0, 0), V3(0, 1, 0));
        pushV(d, V3(cosf(a0) * 0.5f, 0, sinf(a0) * 0.5f), V3(0, 1, 0));
        pushV(d, V3(cosf(a1) * 0.5f, 0, sinf(a1) * 0.5f), V3(0, 1, 0));
    }
    return makeMesh(d);
}

static const char* VS = R"(#version 300 es
layout(location=0) in vec3 aPos; layout(location=1) in vec3 aNrm;
uniform mat4 uVP; uniform mat4 uM; uniform mat3 uN;
out vec3 vN; out vec3 vW;
void main(){ vec4 w=uM*vec4(aPos,1.0); vW=w.xyz; vN=uN*aNrm; gl_Position=uVP*w; })";
static const char* FS = R"(#version 300 es
precision highp float;
in vec3 vN; in vec3 vW;
uniform vec4 uColor; uniform float uEmit; uniform float uSpec; uniform float uGrid;
uniform vec3 uSky; uniform vec3 uGnd; uniform vec3 uLight; uniform vec3 uCam;
uniform vec3 uFog; uniform float uFogOn; uniform float uLin;
out vec4 o;
void main(){
  vec3 n=normalize(vN);
  vec3 c=uColor.rgb;
  if(uGrid>0.5){
    vec2 g=abs(fract(vW.xz*0.5)-0.5);
    float l=0.5-max(g.x,g.y);
    float w=fwidth(vW.x*0.5)+fwidth(vW.z*0.5);
    c*=mix(0.86,1.0,smoothstep(0.0,w*1.2+0.004,l));
  }
  vec3 lit=c*(mix(uGnd,uSky,n.y*0.5+0.5)*0.62+max(dot(n,uLight),0.0)*0.5);
  vec3 v=normalize(uCam-vW); vec3 h=normalize(uLight+v);
  lit+=vec3(pow(max(dot(n,h),0.0),48.0)*uSpec);
  vec3 col=mix(lit,c,uEmit);
  if(uFogOn>0.5){ float d=length(uCam-vW); col=mix(col,uFog,clamp((d-30.0)/140.0,0.0,1.0)); }
  if(uLin>0.5) col=pow(max(col,vec3(0.0)),vec3(2.2));
  o=vec4(col,uColor.a);
})";

struct Draw {
    Mesh* mesh; V3 p; Q q; V3 s; float r, g, b, a; float emit, spec; int flags;
};
enum { F_GRID = 1, F_TRANS = 2, F_OVER = 4 };

struct Renderer {
    GLuint prog = 0;
    GLint uVP, uM, uN, uColor, uEmit, uSpec, uGrid, uSky, uGnd, uLight, uCam, uFog, uFogOn, uLin;
    Mesh cube, cyl, sphere, disc;
    std::vector<Draw> draws;
    V3 sky, gnd, fog; bool fogOn = false; float clear[3] = {0, 0, 0};
    bool srgb = true;
} R;

static GLuint compile(GLenum t, const char* src) {
    std::string code = src;
#if defined(_WIN32)
    code.replace(code.find("#version 300 es"), 15, "#version 330 core");  // desktop GL
#endif
    const char* s = code.c_str();
    GLuint sh = glCreateShader(t); glShaderSource(sh, 1, &s, nullptr); glCompileShader(sh);
    GLint ok; glGetShaderiv(sh, GL_COMPILE_STATUS, &ok);
    if (!ok) { char b[1024]; glGetShaderInfoLog(sh, 1024, nullptr, b); LOG("shader: %s", b); }
    return sh;
}
static void initRenderer() {
    R.prog = glCreateProgram();
    glAttachShader(R.prog, compile(GL_VERTEX_SHADER, VS));
    glAttachShader(R.prog, compile(GL_FRAGMENT_SHADER, FS));
    glLinkProgram(R.prog);
    auto U = [](const char* n) { return glGetUniformLocation(R.prog, n); };
    R.uVP = U("uVP"); R.uM = U("uM"); R.uN = U("uN"); R.uColor = U("uColor"); R.uEmit = U("uEmit");
    R.uSpec = U("uSpec"); R.uGrid = U("uGrid"); R.uSky = U("uSky"); R.uGnd = U("uGnd"); R.uLight = U("uLight");
    R.uCam = U("uCam"); R.uFog = U("uFog"); R.uFogOn = U("uFogOn"); R.uLin = U("uLin");
    R.cube = buildCube(); R.cyl = buildCylinder(28); R.sphere = buildSphere(28, 18); R.disc = buildDisc(32);
}
struct Col { float r, g, b; };
static void add(Mesh* m, V3 p, Q q, V3 s, Col c, float a = 1, float emit = 0, float spec = 0.15f, int flags = 0) {
    R.draws.push_back({m, p, q, s, c.r, c.g, c.b, a, emit, spec, flags});
}
static void addBox(V3 p, Q q, V3 half, Col c, float emit = 0, float spec = 0.15f, int flags = 0, float a = 1) {
    add(&R.cube, p, q, half * 2.f, c, a, emit, spec, flags);
}

static void renderEye(const M4& VP, V3 cam) {
    glUseProgram(R.prog);
    glUniformMatrix4fv(R.uVP, 1, GL_FALSE, VP.m);
    glUniform3f(R.uSky, R.sky.x, R.sky.y, R.sky.z);
    glUniform3f(R.uGnd, R.gnd.x, R.gnd.y, R.gnd.z);
    V3 L = norm(V3(0.4f, 0.9f, 0.3f));
    glUniform3f(R.uLight, L.x, L.y, L.z);
    glUniform3f(R.uCam, cam.x, cam.y, cam.z);
    glUniform3f(R.uFog, R.fog.x, R.fog.y, R.fog.z);
    glUniform1f(R.uFogOn, R.fogOn ? 1.f : 0.f);
    glUniform1f(R.uLin, R.srgb ? 1.f : 0.f);
    for (int pass = 0; pass < 3; pass++) {
        if (pass == 0) { glEnable(GL_DEPTH_TEST); glDepthMask(GL_TRUE); glDisable(GL_BLEND); }
        if (pass == 1) { glEnable(GL_DEPTH_TEST); glDepthMask(GL_FALSE); glEnable(GL_BLEND); glBlendFunc(GL_SRC_ALPHA, GL_ONE_MINUS_SRC_ALPHA); }
        if (pass == 2) { glDisable(GL_DEPTH_TEST); glDepthMask(GL_FALSE); glEnable(GL_BLEND); }
        for (auto& d : R.draws) {
            int p = (d.flags & F_OVER) ? 2 : (d.flags & F_TRANS) ? 1 : 0;
            if (p != pass) continue;
            M4 M = trs(d.p, d.q, d.s);
            float r[9]; rotCols(d.q, r);
            float n[9];
            for (int i = 0; i < 3; i++) { n[i] = r[i] / d.s.x; n[3 + i] = r[3 + i] / d.s.y; n[6 + i] = r[6 + i] / d.s.z; }
            glUniformMatrix4fv(R.uM, 1, GL_FALSE, M.m);
            glUniformMatrix3fv(R.uN, 1, GL_FALSE, n);
            glUniform4f(R.uColor, d.r, d.g, d.b, d.a);
            glUniform1f(R.uEmit, d.emit);
            glUniform1f(R.uSpec, d.spec);
            glUniform1f(R.uGrid, (d.flags & F_GRID) ? 1.f : 0.f);
            glBindVertexArray(d.mesh->vao);
            glDrawArrays(GL_TRIANGLES, 0, d.mesh->count);
        }
    }
    glBindVertexArray(0);
    glDepthMask(GL_TRUE);
}

// ============================================================ voxel font (5x7)
struct Glyph { char c; const char* b; };
static const Glyph FONT[] = {
    {'A', ".###.#...##...#######...##...##...#"}, {'B', "####.#...##...#####.#...##...#####."},
    {'C', ".###.#...##....#....#....#...#.###."}, {'D', "####.#...##...##...##...##...#####."},
    {'E', "######....#....####.#....#....#####"}, {'F', "######....#....####.#....#....#...."},
    {'G', ".###.#...##....#.####...##...#.####"}, {'H', "#...##...##...#######...##...##...#"},
    {'I', ".###...#....#....#....#....#...###."}, {'J', "..###...#....#....#....#.#..#..##.."},
    {'K', "#...##..#.#.#..##...#.#..#..#.#...#"}, {'L', "#....#....#....#....#....#....#####"},
    {'M', "#...###.###.#.##.#.##...##...##...#"}, {'N', "#...##...###..##.#.##..###...##...#"},
    {'O', ".###.#...##...##...##...##...#.###."}, {'P', "####.#...##...#####.#....#....#...."},
    {'Q', ".###.#...##...##...##.#.##..#..##.#"}, {'R', "####.#...##...#####.#.#..#..#.#...#"},
    {'S', ".#####....#.....###.....#....#####."}, {'T', "#####..#....#....#....#....#....#.."},
    {'U', "#...##...##...##...##...##...#.###."}, {'V', "#...##...##...##...##...#.#.#...#.."},
    {'W', "#...##...##...##.#.##.#.##.#.#.#.#."}, {'X', "#...##...#.#.#...#...#.#.#...##...#"},
    {'Y', "#...##...#.#.#...#....#....#....#.."}, {'Z', "#####....#...#...#...#...#....#####"},
    {'0', ".###.#...##..###.#.###..##...#.###."}, {'1', "..#...##....#....#....#....#...###."},
    {'2', ".###.#...#....#...#...#...#...#####"}, {'3', "####.....#....#.###.....#....#####."},
    {'4', "...#...##..#.#.#..#.#####...#....#."}, {'5', "######....####.....#....##...#.###."},
    {'6', ".###.#....#....####.#...##...#.###."}, {'7', "#####....#...#...#...#....#....#..."},
    {'8', ".###.#...##...#.###.#...##...#.###."}, {'9', ".###.#...##...#.####....#....#.###."},
    {':', "......#....#.........#....#........"}, {'/', "....#....#...#...#...#...#....#...."},
    {'-', "...............#####..............."},
    {'m', "..........##.#.#.#.##.#.##.#.##.#.#"}, {'a', "...........###.....#.#####...#.####"},
    {'r', "..........#.##.##..##....#....#...."}, {'h', "#....#....#.##.##..##...##...##...#"},
    {'y', ".....#...##...#.####....##...#.###."}, {'s', "...........#####.....###.....#####."},
    {'i', "..#........##....#....#....#...###."}, {'c', "...........###.#....#....#...#.###."},
};
static const char* glyphFor(char c) {
    for (auto& g : FONT) if (g.c == c) return g.b;
    char u = (char)toupper(c);
    for (auto& g : FONT) if (g.c == u) return g.b;
    return nullptr;
}
static std::vector<V3> buildText(const char* s) {
    std::vector<V3> px;
    int n = (int)strlen(s);
    float w = n * 6 - 1;
    for (int i = 0; i < n; i++) {
        const char* b = glyphFor(s[i]);
        if (!b) continue;
        for (int r = 0; r < 7; r++)
            for (int c = 0; c < 5; c++)
                if (b[r * 5 + c] == '#') px.push_back(V3(i * 6 + c - w * 0.5f + 0.5f, 3.f - r, 0));
    }
    return px;
}
static void drawText(const std::vector<V3>& px, V3 pos, Q q, float size, Col c, float emit = 1, int flags = 0, float a = 1) {
    for (auto& p : px) addBox(pos + qrot(q, p * size), q, V3(size, size, size) * 0.46f, c, emit, 0.1f, flags, a);
}

// ============================================================ marPhysics 1
enum Kind { K_PLAYER, K_HAND, K_NPC, K_CRATE, K_BALL, K_TOOL, K_STATIC };
enum { IT_NONE, IT_CRATE, IT_BALL, IT_PLANK, IT_GUN, IT_PEDESTAL };  // what a body is, for drawing/reuse
struct Box { V3 c, h; };
struct Sph { V3 o; float r; };
struct Body {
    Kind kind; V3 x, v, w; Q q; float im = 0; V3 iI; float radius = 0; float mu = 0.6f;
    std::vector<Box> boxes; std::vector<Sph> sph; float mass = 1;
    bool alive = true;   // removed objects are switched off (and reused by the spawner)
    int owner = -1;      // which Mar a body part belongs to (-1: none)
    int item = IT_NONE;  // crate / ball / plank / spawner / pedestal
    float rest = 0;      // bounciness
    V3 invIw(V3 t) const { V3 l = qrot(conj(q), t); return qrot(q, mulc(l, iI)); }
    V3 velAt(V3 p) const { return v + cross(w, p - x); }
    void impulse(V3 J, V3 p) { v += J * im; w += invIw(cross(p - x, J)); }
};
struct Ct {
    int a, b; V3 p, n; float d; uint64_t key = 0;  // key identifies the same contact from step to step (warm starting)
    V3 ra, rb, t1, t2; float kn, kt1, kt2, mu, bias, jn = 0, jt1 = 0, jt2 = 0;
};

// one Mar: an active ragdoll (13 rigid bodies, 12 joints, muscle motors only)
struct Npc {
    int rd[13] = {}; int j0 = 0; bool alive = true;  // body indices, first of its 12 joints
    bool limp = false, walking = false, recover = false; float limpT = 0, upT = 0, calmT = 0;
    int gu = 0, guSide = 1, guTries = 0; float guT = 0, restT = 0; V3 guFrom[12];  // physical get-up state
    float settleT = 0;   // after getting up: steady yourself before walking anywhere
    float recT = 0;      // time spent in catch steps
    float orbitSide = 1; // which way Mar paces around you
    float heading = 0; int gait = 0; float gaitT = 0; bool footDown[2] = {false, false};
};
struct World {
    std::vector<Body> B;
    std::vector<Ct> cts;
    int player = 0, hand[2] = {1, 2};
    bool gravity = false, grounded = false;
    std::vector<Npc> npcs;        // every Mar in the world (the first one plus any you spawn)
    int gun = -1, pedestal = -1;  // the marSpawner and the stand it rests on
    int spawnSel = 0; float spawnCool = 0;
    // per-step inputs
    V3 moveVel; bool jumpReq = false;
    int grab[2] = {-1, -1}; Q handQ[2];
    int ignoreBody[2] = {-1, -1}; float ignoreT[2] = {0, 0};  // just let go of this: don't snag on it while it falls clear
    // physics hands: muscle targets from the controllers, solver scratch
    V3 hTgt[2], hTgtV[2], hAccL[2], hAccA[2], hTv[2], hTw[2]; Q hTgtQ[2]; bool hActive[2] = {false, false}; float hMlin[2] = {0, 0};
    V3 handOffPrev[2], handOffCur[2]; bool handOn[2] = {false, false};
} W;

static const float PLAYER_R = 0.25f;
// ---------------- joints (marPhysics 1): ball-socket constraint + torque-limited angular motor
struct M3 { float m[9]; };  // row-major
static M3 m3cols(V3 a, V3 b, V3 c) { return {{a.x, b.x, c.x, a.y, b.y, c.y, a.z, b.z, c.z}}; }
static V3 m3mul(const M3& A, V3 v) {
    return {A.m[0] * v.x + A.m[1] * v.y + A.m[2] * v.z, A.m[3] * v.x + A.m[4] * v.y + A.m[5] * v.z, A.m[6] * v.x + A.m[7] * v.y + A.m[8] * v.z};
}
static M3 m3inv(const M3& A) {
    const float* m = A.m;
    float c0 = m[4] * m[8] - m[5] * m[7], c1 = m[5] * m[6] - m[3] * m[8], c2 = m[3] * m[7] - m[4] * m[6];
    float det = m[0] * c0 + m[1] * c1 + m[2] * c2;
    M3 r{};
    if (fabsf(det) < 1e-12f) return r;
    float id = 1.f / det;
    r.m[0] = c0 * id; r.m[1] = (m[2] * m[7] - m[1] * m[8]) * id; r.m[2] = (m[1] * m[5] - m[2] * m[4]) * id;
    r.m[3] = c1 * id; r.m[4] = (m[0] * m[8] - m[2] * m[6]) * id; r.m[5] = (m[2] * m[3] - m[0] * m[5]) * id;
    r.m[6] = c2 * id; r.m[7] = (m[1] * m[6] - m[0] * m[7]) * id; r.m[8] = (m[0] * m[4] - m[1] * m[3]) * id;
    return r;
}
enum JMode { J_REL, J_WORLD_CHILD, J_DRIVE_PARENT };
struct Joint {
    int a, b; V3 la, lb;      // parent / child body, local anchors
    float maxT = 100, k = 18; // muscle strength (N*m) and stiffness (1/s)
    int mode = J_REL; Q target;
    V3 lo, hi;                // anatomical limits: rotation-vector components (parent frame) relative to rest pose
    V3 ra, rb, bias, tgt, accA; M3 Kinv, Minv; float lim = 0;
    int lact[3]; V3 lax[3]; float lM[3], lB[3], lAcc[3];
    V3 accL, prevL, prevA; float prevH = 0;  // warm starting (persists between steps)
};
static Q qFromRotVec(V3 r) { float a = len(r); return a < 1e-6f ? Q() : qaxis(r / a, a); }
static float comp(V3 v, int i) { return i == 0 ? v.x : i == 1 ? v.y : v.z; }
static std::vector<Joint> g_joints;
enum { R_PELVIS, R_TORSO, R_HEAD, R_THIGH_L, R_SHIN_L, R_FOOT_L, R_THIGH_R, R_SHIN_R, R_FOOT_R, R_UARM_L, R_FARM_L, R_UARM_R, R_FARM_R, R_COUNT };
enum { J_SPINE, J_NECK, J_HIP_L, J_KNEE_L, J_ANKLE_L, J_HIP_R, J_KNEE_R, J_ANKLE_R, J_SH_L, J_EL_L, J_SH_R, J_EL_R };
static Q qnlerp(Q a, Q b, float u) {
    if (a.x * b.x + a.y * b.y + a.z * b.z + a.w * b.w < 0) b = {-b.x, -b.y, -b.z, -b.w};
    return qnorm(Q{a.x + (b.x - a.x) * u, a.y + (b.y - a.y) * u, a.z + (b.z - a.z) * u, a.w + (b.w - a.w) * u});
}

static Body makeBoxBody(Kind k, float mass, V3 inertiaDims) {
    Body b; b.kind = k; b.mass = mass; b.im = 1.f / mass;
    float w = inertiaDims.x, h = inertiaDims.y, l = inertiaDims.z;
    b.iI = V3(12.f / (mass * (h * h + l * l)), 12.f / (mass * (w * w + l * l)), 12.f / (mass * (w * w + h * h)));
    return b;
}
static void clearWarm();
// ---------------- building things: Mar, props, the marSpawner
struct NpcPart { V3 c, h; float m, mu; };
static const NpcPart NPC_PARTS[R_COUNT] = {
    {{0, 0.95f, 0}, {0.15f, 0.08f, 0.10f}, 10, 0.5f},          // pelvis
    {{0, 1.25f, 0}, {0.17f, 0.20f, 0.11f}, 25, 0.5f},          // torso
    {{0, 1.62f, 0}, {0.10f, 0.12f, 0.11f}, 5, 0.5f},           // head
    {{-0.1f, 0.665f, 0}, {0.065f, 0.21f, 0.07f}, 8, 0.5f},     // thigh L
    {{-0.1f, 0.255f, 0}, {0.055f, 0.19f, 0.06f}, 4, 0.5f},     // shin L
    {{-0.1f, 0.03f, 0.05f}, {0.05f, 0.03f, 0.12f}, 1.5f, 1.0f}, // foot L
    {{0.1f, 0.665f, 0}, {0.065f, 0.21f, 0.07f}, 8, 0.5f},      // thigh R
    {{0.1f, 0.255f, 0}, {0.055f, 0.19f, 0.06f}, 4, 0.5f},      // shin R
    {{0.1f, 0.03f, 0.05f}, {0.05f, 0.03f, 0.12f}, 1.5f, 1.0f},  // foot R
    {{-0.235f, 1.28f, 0}, {0.045f, 0.13f, 0.05f}, 2.5f, 0.5f}, // upper arm L
    {{-0.235f, 1.01f, 0}, {0.04f, 0.13f, 0.045f}, 1.5f, 0.5f}, // forearm L
    {{0.235f, 1.28f, 0}, {0.045f, 0.13f, 0.05f}, 2.5f, 0.5f},  // upper arm R
    {{0.235f, 1.01f, 0}, {0.04f, 0.13f, 0.045f}, 1.5f, 0.5f},  // forearm R
};
struct NpcJoint { int a, b; V3 anchor; float maxT, k; V3 lo, hi; };
// limits: x = bend forward/back, y = twist, z = side.  Knees/elbows only bend one way.
static const NpcJoint NPC_JOINTS[12] = {
    {R_PELVIS, R_TORSO, {0, 1.04f, 0}, 300, 20, {-0.5f, -0.6f, -0.5f}, {1.1f, 0.6f, 0.5f}},
    {R_TORSO, R_HEAD, {0, 1.48f, 0}, 60, 15, {-0.6f, -1.1f, -0.5f}, {0.8f, 1.1f, 0.5f}},
    {R_PELVIS, R_THIGH_L, {-0.1f, 0.875f, 0}, 300, 20, {-2.3f, -0.6f, -0.9f}, {0.5f, 0.6f, 0.35f}},
    {R_THIGH_L, R_SHIN_L, {-0.1f, 0.455f, 0}, 250, 20, {0.f, -0.15f, -0.1f}, {2.6f, 0.15f, 0.1f}},
    {R_SHIN_L, R_FOOT_L, {-0.1f, 0.065f, 0}, 150, 20, {-0.6f, -0.3f, -0.35f}, {0.9f, 0.3f, 0.35f}},
    {R_PELVIS, R_THIGH_R, {0.1f, 0.875f, 0}, 300, 20, {-2.3f, -0.6f, -0.35f}, {0.5f, 0.6f, 0.9f}},
    {R_THIGH_R, R_SHIN_R, {0.1f, 0.455f, 0}, 250, 20, {0.f, -0.15f, -0.1f}, {2.6f, 0.15f, 0.1f}},
    {R_SHIN_R, R_FOOT_R, {0.1f, 0.065f, 0}, 150, 20, {-0.6f, -0.3f, -0.35f}, {0.9f, 0.3f, 0.35f}},
    {R_TORSO, R_UARM_L, {-0.235f, 1.41f, 0}, 60, 12, {-3.1f, -1.3f, -2.9f}, {0.9f, 1.3f, 0.6f}},
    {R_UARM_L, R_FARM_L, {-0.235f, 1.145f, 0}, 40, 12, {-2.6f, -1.3f, -0.1f}, {0.f, 1.3f, 0.1f}},
    {R_TORSO, R_UARM_R, {0.235f, 1.41f, 0}, 60, 12, {-3.1f, -1.3f, -0.6f}, {0.9f, 1.3f, 2.9f}},
    {R_UARM_R, R_FARM_R, {0.235f, 1.145f, 0}, 40, 12, {-2.6f, -1.3f, -0.1f}, {0.f, 1.3f, 0.1f}},
};
// a Mar standing with its feet at O, facing `heading`; reuses a removed Mar's bodies and joints if there is one
static int spawnNpc(V3 O, float heading) {
    int ni = -1;
    for (size_t i = 0; i < W.npcs.size(); i++) if (!W.npcs[i].alive) { ni = (int)i; break; }
    bool fresh = ni < 0;
    if (fresh) { ni = (int)W.npcs.size(); W.npcs.push_back(Npc()); }
    Npc& n = W.npcs[ni];
    int keep[R_COUNT]; memcpy(keep, n.rd, sizeof(keep));
    int j0 = fresh ? (int)g_joints.size() : n.j0;
    n = Npc(); n.j0 = j0; n.heading = heading;
    Q hq = qaxis(V3(0, 1, 0), heading);
    for (int i = 0; i < R_COUNT; i++) {
        if (fresh) {
            Body b = makeBoxBody(K_NPC, NPC_PARTS[i].m, NPC_PARTS[i].h * 2.f);
            b.boxes.push_back({V3(), NPC_PARTS[i].h});
            b.mu = NPC_PARTS[i].mu;
            n.rd[i] = (int)W.B.size();
            W.B.push_back(b);
        } else n.rd[i] = keep[i];
        Body& b = W.B[n.rd[i]];
        b.x = O + rotY(heading, NPC_PARTS[i].c); b.q = hq; b.v = V3(); b.w = V3();
        b.alive = true; b.owner = ni;
    }
    for (int k = 0; k < 12; k++) {
        const NpcJoint& d = NPC_JOINTS[k];
        Joint j; j.a = n.rd[d.a]; j.b = n.rd[d.b];
        j.la = d.anchor - NPC_PARTS[d.a].c; j.lb = d.anchor - NPC_PARTS[d.b].c;  // body-local anchors (same for any heading)
        j.maxT = d.maxT; j.k = d.k; j.lo = d.lo; j.hi = d.hi;
        if (fresh) g_joints.push_back(j); else g_joints[j0 + k] = j;
    }
    return ni;
}
static void releaseGrabsOn(int body) { for (int k = 0; k < 2; k++) if (W.grab[k] == body) W.grab[k] = -1; }
static void despawnNpc(int ni) {
    Npc& n = W.npcs[ni];
    n.alive = false;
    for (int i = 0; i < R_COUNT; i++) { W.B[n.rd[i]].alive = false; releaseGrabsOn(n.rd[i]); }
}
static void despawnBody(int bi) { W.B[bi].alive = false; releaseGrabsOn(bi); }
static int reuseOrNew(int item) {  // a removed body of the same kind, or a new slot
    for (size_t i = 0; i < W.B.size(); i++) if (!W.B[i].alive && W.B[i].item == item) return (int)i;
    W.B.push_back(Body());
    return (int)W.B.size() - 1;
}
static int spawnCrate(V3 pos, float yaw) {
    int i = reuseOrNew(IT_CRATE);
    Body b = makeBoxBody(K_CRATE, 10.f, V3(0.44f, 0.44f, 0.44f));
    b.boxes.push_back({V3(), V3(0.22f, 0.22f, 0.22f)});
    b.mu = 0.6f; b.item = IT_CRATE; b.x = pos; b.q = qaxis(V3(0, 1, 0), yaw);
    W.B[i] = b; return i;
}
static int spawnPlank(V3 pos, float yaw) {
    int i = reuseOrNew(IT_PLANK);
    Body b = makeBoxBody(K_CRATE, 5.f, V3(1.2f, 0.06f, 0.24f));
    b.boxes.push_back({V3(), V3(0.6f, 0.03f, 0.12f)});
    b.mu = 0.7f; b.item = IT_PLANK; b.x = pos; b.q = qaxis(V3(0, 1, 0), yaw);
    W.B[i] = b; return i;
}
static const float BALL_R = 0.14f;
static int spawnBall(V3 pos) {
    int i = reuseOrNew(IT_BALL);
    Body b; b.kind = K_BALL; b.mass = 1.5f; b.im = 1.f / b.mass;
    float ii = 1.f / (0.4f * b.mass * BALL_R * BALL_R);  // solid sphere
    b.iI = V3(ii, ii, ii); b.radius = BALL_R; b.sph = {{V3(), BALL_R}};
    b.mu = 0.7f; b.rest = 0.55f; b.item = IT_BALL; b.x = pos;
    W.B[i] = b; return i;
}
// the marSpawner: a 1 kg tool; barrel along local -Z, grip below
static const V3 GUN_GRIP(0, -0.07f, 0.05f), GUN_MUZZLE(0, 0.005f, -0.19f);
static Body makeGunBody() {
    Body g = makeBoxBody(K_TOOL, 1.0f, V3(0.06f, 0.16f, 0.24f));
    g.boxes.push_back({V3(0, 0, -0.02f), V3(0.028f, 0.04f, 0.11f)});  // body
    g.boxes.push_back({GUN_GRIP, V3(0.021f, 0.045f, 0.024f)});        // grip
    g.mu = 0.8f; g.item = IT_GUN;
    return g;
}
static void placeGunOnPedestal() {
    if (W.gun < 0 || W.pedestal < 0) return;
    Body& g = W.B[W.gun]; const Body& p = W.B[W.pedestal];
    releaseGrabsOn(W.gun);
    g.q = qaxis(V3(0, 0, 1), PI / 2);  // lying on its side, barrel pointing away from you
    g.x = p.x + V3(0, p.boxes[0].h.y + 0.03f, 0);
    g.v = V3(); g.w = V3(); g.alive = true;
}
static void resetWorld(bool full) {
    W = World();  // every field back to its default, so nothing leaks from a previous world
    W.B.clear();
    Body p; p.kind = K_PLAYER; p.mass = 70; p.im = 1.f / 70; p.radius = PLAYER_R; p.mu = 0; p.x = V3(0, PLAYER_R, 0);
    // body collider: the white ball plus invisible waist and chest spheres so you can't fit under things
    p.sph = {{V3(0, 0, 0), PLAYER_R}, {V3(0, 0.55f, 0), 0.2f}, {V3(0, 0.95f, 0), 0.2f}};
    W.B.push_back(p);
    for (int i = 0; i < 2; i++) {
        Body h = makeBoxBody(K_HAND, 0.6f, V3(0.036f, 0.09f, 0.18f));  // a flat hand-sized rectangle, 0.6 kg
        h.boxes.push_back({V3(), V3(0.018f, 0.045f, 0.09f)});
        h.mu = 1.0f;
        W.B.push_back(h);
    }
    W.player = 0; W.hand[0] = 1; W.hand[1] = 2; g_joints.clear(); clearWarm();
    W.grab[0] = W.grab[1] = -1; W.hActive[0] = W.hActive[1] = false;
    if (!full) return;
    spawnNpc(V3(0, 0, -3.0f), 0.f);  // Mar stands 3 m in front of you, facing you
    // Crates
    V3 cp[5] = {{2.4f, 0.22f, -2.6f}, {2.9f, 0.22f, -2.9f}, {2.65f, 0.67f, -2.75f}, {-2.3f, 0.22f, -3.4f}, {-2.0f, 0.22f, -2.6f}};
    for (auto& c : cp) {
        Body b = makeBoxBody(K_CRATE, 10.f, V3(0.44f, 0.44f, 0.44f));
        b.boxes.push_back({V3(0, 0, 0), V3(0.22f, 0.22f, 0.22f)});
        b.x = c; b.mu = 0.6f; b.item = IT_CRATE;
        W.B.push_back(b);
    }
#ifndef MARPHYS_NO_GUN_WORLD
    // a stand to your right with the marSpawner lying on top
    Body ped; ped.kind = K_STATIC; ped.im = 0; ped.mass = 0; ped.mu = 0.9f; ped.item = IT_PEDESTAL;
    ped.boxes.push_back({V3(), V3(0.14f, 0.45f, 0.14f)});
    ped.x = V3(0.75f, 0.45f, -0.45f);
    W.pedestal = (int)W.B.size(); W.B.push_back(ped);
    W.gun = (int)W.B.size(); W.B.push_back(makeGunBody());
    placeGunOnPedestal();
#endif
}

static bool pointInBox(V3 c, const Body& b, const Box& bx, V3& n, float& d) {
    V3 bc = b.x + qrot(b.q, bx.c);
    V3 l = qrot(conj(b.q), c - bc);
    V3 h = bx.h;
    float px = h.x - fabsf(l.x), py = h.y - fabsf(l.y), pz = h.z - fabsf(l.z);
    if (px <= 0 || py <= 0 || pz <= 0) return false;
    V3 nl;
    if (px < py && px < pz) { nl = V3(l.x > 0 ? 1.f : -1.f, 0, 0); d = px; }
    else if (py < pz) { nl = V3(0, l.y > 0 ? 1.f : -1.f, 0); d = py; }
    else { nl = V3(0, 0, l.z > 0 ? 1.f : -1.f); d = pz; }
    n = qrot(b.q, nl);
    return true;
}
static bool sphereBox(V3 c, float r, const Body& b, const Box& bx, V3& p, V3& n, float& d) {
    V3 bc = b.x + qrot(b.q, bx.c);
    V3 l = qrot(conj(b.q), c - bc);
    V3 h = bx.h;
    if (fabsf(l.x) > h.x + r || fabsf(l.y) > h.y + r || fabsf(l.z) > h.z + r) return false;
    V3 cl(clampf(l.x, -h.x, h.x), clampf(l.y, -h.y, h.y), clampf(l.z, -h.z, h.z));
    V3 dl = l - cl;
    float dist = len(dl);
    if (dist > 1e-5f) {
        if (dist >= r) return false;
        n = qrot(b.q, dl / dist); d = r - dist; p = bc + qrot(b.q, cl);
        return true;
    }
    float pd; V3 nn;
    if (!pointInBox(c, b, bx, nn, pd)) return false;
    n = nn; d = pd + r; p = c;
    return true;
}
static float boxDistance(V3 c, const Body& b, const Box& bx, V3& closestLocalBody) {
    V3 bc = b.x + qrot(b.q, bx.c);
    V3 l = qrot(conj(b.q), c - bc);
    V3 cl(clampf(l.x, -bx.h.x, bx.h.x), clampf(l.y, -bx.h.y, bx.h.y), clampf(l.z, -bx.h.z, bx.h.z));
    closestLocalBody = cl + bx.c;
    return len(l - cl);
}

// contact identity: bodies, which shapes, which corner/sample point
static uint64_t ckey(int a, int b, int sa, int sb, int feat, int type) {
    return ((uint64_t)(a & 0xFFF) << 44) | ((uint64_t)((b + 1) & 0xFFF) << 32) | ((uint64_t)(sa & 0x3F) << 20) | ((uint64_t)(sb & 0x3F) << 12) |
           ((uint64_t)(feat & 0xFF) << 2) | (uint64_t)(type & 3);
}
static void addCt(int a, int b, V3 p, V3 n, float d, uint64_t key) {
    Ct c; c.a = a; c.b = b; c.p = p; c.n = n; c.d = d; c.key = key;
    W.cts.push_back(c);
}
static void corners(const Body& b, const Box& bx, V3 out[8]) {
    int k = 0;
    for (int i = -1; i <= 1; i += 2)
        for (int j = -1; j <= 1; j += 2)
            for (int m = -1; m <= 1; m += 2)
                out[k++] = b.x + qrot(b.q, bx.c + V3(bx.h.x * i, bx.h.y * j, bx.h.z * m));
}
// 26 sample points (corners, edge midpoints, face centres) so face-through-face hits are caught too
static int samplePts(const Body& b, const Box& bx, V3 out[26]) {
    int k = 0;
    for (int i = -1; i <= 1; i++)
        for (int j = -1; j <= 1; j++)
            for (int m = -1; m <= 1; m++)
                if (i || j || m) out[k++] = b.x + qrot(b.q, bx.c + V3(bx.h.x * i, bx.h.y * j, bx.h.z * m));
    return k;
}
static float boundR(const Body& b) {
    if (b.radius > 0) { float r = 0; for (auto& sp : b.sph) r = std::max(r, len(sp.o) + sp.r); return r; }
    float r = 0;
    for (auto& bx : b.boxes) r = std::max(r, len(bx.c) + len(bx.h));
    return r;
}

static void genContacts() {
    W.cts.clear();
    int n = (int)W.B.size();
    // ground plane y = 0
    for (int i = 0; i < n; i++) {
        Body& b = W.B[i];
        if (!b.alive || b.im == 0) continue;  // removed, or static (the pedestal stands on the floor)
        if (b.kind == K_HAND && !W.hActive[i - W.hand[0]]) continue;
        if (b.radius > 0) {
            if (b.x.y < b.radius) addCt(i, -1, V3(b.x.x, 0, b.x.z), V3(0, 1, 0), b.radius - b.x.y, ckey(i, -1, 0, 0, 255, 0));
        } else {
            for (size_t bi = 0; bi < b.boxes.size(); bi++) {
                V3 c[8]; corners(b, b.boxes[bi], c);
                for (int q = 0; q < 8; q++) if (c[q].y < 0) addCt(i, -1, c[q], V3(0, 1, 0), -c[q].y, ckey(i, -1, (int)bi, 0, q, 0));
            }
        }
    }
    // body pairs
    for (int i = 0; i < n; i++)
        for (int j = i + 1; j < n; j++) {
            Body &A = W.B[i], &Bb = W.B[j];
            if (!A.alive || !Bb.alive) continue;
            if (A.im == 0 && Bb.im == 0) continue;
            bool ha = A.kind == K_HAND, hb = Bb.kind == K_HAND;
            if ((ha || A.kind == K_PLAYER) && (hb || Bb.kind == K_PLAYER)) continue;
            if (A.owner >= 0 && A.owner == Bb.owner) continue;  // parts of the same Mar are held by joints
            if ((A.kind == K_TOOL && Bb.kind == K_PLAYER) || (Bb.kind == K_TOOL && A.kind == K_PLAYER)) continue;
            if (ha) { int k = i - W.hand[0]; if (W.grab[k] == j || !W.hActive[k] || (W.ignoreT[k] > 0 && W.ignoreBody[k] == j)) continue; }
            if (hb) { int k = j - W.hand[0]; if (W.grab[k] == i || !W.hActive[k] || (W.ignoreT[k] > 0 && W.ignoreBody[k] == i)) continue; }
            if (len(A.x - Bb.x) > boundR(A) + boundR(Bb)) continue;
            if (A.radius > 0 && Bb.radius > 0) {  // sphere vs sphere (balls, your body)
                for (size_t si = 0; si < A.sph.size(); si++) for (size_t sj = 0; sj < Bb.sph.size(); sj++) {
                    V3 ca = A.x + A.sph[si].o, cb = Bb.x + Bb.sph[sj].o; V3 d = ca - cb; float dist = len(d), rr = A.sph[si].r + Bb.sph[sj].r;
                    if (dist >= rr || dist < 1e-6f) continue;
                    V3 nn = d / dist;
                    addCt(i, j, cb + nn * Bb.sph[sj].r, nn, rr - dist, ckey(i, j, (int)si, (int)sj, 0, 1));
                }
            } else if (A.radius > 0 && Bb.radius <= 0) {
                for (size_t si = 0; si < A.sph.size(); si++) for (size_t bi = 0; bi < Bb.boxes.size(); bi++) { V3 p, nn; float d; if (sphereBox(A.x + A.sph[si].o, A.sph[si].r, Bb, Bb.boxes[bi], p, nn, d)) addCt(i, j, p, nn, d, ckey(i, j, (int)si, (int)bi, 0, 1)); }
            } else if (Bb.radius > 0 && A.radius <= 0) {
                for (size_t si = 0; si < Bb.sph.size(); si++) for (size_t bi = 0; bi < A.boxes.size(); bi++) { V3 p, nn; float d; if (sphereBox(Bb.x + Bb.sph[si].o, Bb.sph[si].r, A, A.boxes[bi], p, nn, d)) addCt(j, i, p, nn, d, ckey(j, i, (int)si, (int)bi, 0, 1)); }
            } else if (A.radius <= 0 && Bb.radius <= 0) {
                for (size_t ai = 0; ai < A.boxes.size(); ai++) {
                    V3 c[26]; int nc = samplePts(A, A.boxes[ai], c);
                    for (int q = 0; q < nc; q++) for (size_t bi = 0; bi < Bb.boxes.size(); bi++) { V3 nn; float d; if (pointInBox(c[q], Bb, Bb.boxes[bi], nn, d)) addCt(i, j, c[q], nn, d, ckey(i, j, (int)ai, (int)bi, q, 2)); }
                }
                for (size_t bi = 0; bi < Bb.boxes.size(); bi++) {
                    V3 c[26]; int nc = samplePts(Bb, Bb.boxes[bi], c);
                    for (int q = 0; q < nc; q++) for (size_t ai = 0; ai < A.boxes.size(); ai++) { V3 nn; float d; if (pointInBox(c[q], A, A.boxes[ai], nn, d)) addCt(j, i, c[q], nn, d, ckey(j, i, (int)bi, (int)ai, q, 3)); }
                }
            }
        }
}

static const float GROUND_MU = 0.8f;
// warm starting: contacts that persist start from last step's impulses, so static friction really stays static
struct Warm { float jn, jt1, jt2, h; };
static bool g_wsContacts = false, g_wsJoints = true;  // warm starting: bone connections yes, contacts no (light feet jitter)
static std::unordered_map<uint64_t, Warm> g_warm;
static void clearWarm() { g_warm.clear(); }
static void prepJoint(Joint& j, float h) {
    Body &A = W.B[j.a], &Bb = W.B[j.b];
    j.ra = qrot(A.q, j.la); j.rb = qrot(Bb.q, j.lb);
    V3 e[3] = {{1, 0, 0}, {0, 1, 0}, {0, 0, 1}}, kc[3], mc[3];
    for (int i = 0; i < 3; i++) {
        kc[i] = e[i] * (A.im + Bb.im) + cross(A.invIw(cross(j.ra, e[i])), j.ra) + cross(Bb.invIw(cross(j.rb, e[i])), j.rb);
        mc[i] = A.invIw(e[i]) + Bb.invIw(e[i]);
    }
    j.Kinv = m3inv(m3cols(kc[0], kc[1], kc[2]));
    j.Minv = m3inv(m3cols(mc[0], mc[1], mc[2]));
    V3 perr = (Bb.x + j.rb) - (A.x + j.ra);
    j.bias = perr * (0.25f / h);
    if (len(j.bias) > 4.f) j.bias = norm(j.bias) * 4.f;
    if (j.mode == J_REL) j.tgt = qToRotVec(qmul(qmul(A.q, j.target), conj(Bb.q))) * j.k;
    else if (j.mode == J_WORLD_CHILD) j.tgt = qToRotVec(qmul(j.target, conj(Bb.q))) * j.k - A.w;
    else j.tgt = Bb.w - qToRotVec(qmul(j.target, conj(A.q))) * j.k;
    j.lim = j.maxT * h;
    j.accA = V3();  // muscles are re-solved fresh each step
    // warm start the bone connection from last step
    float ws = (g_wsJoints && j.prevH > 0) ? 0.95f * h / j.prevH : 0.f;
    j.accL = j.prevL * ws;
    A.v -= j.accL * A.im; A.w -= A.invIw(cross(j.ra, j.accL));
    Bb.v += j.accL * Bb.im; Bb.w += Bb.invIw(cross(j.rb, j.accL));
    j.prevH = h;
    V3 rv = qToRotVec(qmul(conj(A.q), Bb.q));
    for (int i = 0; i < 3; i++) {
        float c = comp(rv, i), lo = comp(j.lo, i), hi = comp(j.hi, i);
        j.lact[i] = c > hi ? 1 : (c < lo ? -1 : 0);
        j.lAcc[i] = 0;
        if (!j.lact[i]) continue;
        j.lax[i] = qrot(A.q, i == 0 ? V3(1, 0, 0) : i == 1 ? V3(0, 1, 0) : V3(0, 0, 1));
        j.lM[i] = 1.f / std::max(1e-6f, dot(j.lax[i], A.invIw(j.lax[i]) + Bb.invIw(j.lax[i])));
        j.lB[i] = std::min(0.2f / h * (j.lact[i] > 0 ? c - hi : lo - c), 3.f);
    }
}
static void iterJoint(Joint& j) {
    Body &A = W.B[j.a], &Bb = W.B[j.b];
    // muscle (angular motor, internal torque, strength-limited)
    V3 rel = Bb.w - A.w;
    V3 dl = m3mul(j.Minv, j.tgt - rel);
    V3 na = j.accA + dl;
    float nl = len(na);
    if (nl > j.lim) na = na * (j.lim / nl);
    dl = na - j.accA; j.accA = na;
    A.w -= A.invIw(dl); Bb.w += Bb.invIw(dl);
    // anatomical limits (one-sided)
    for (int i = 0; i < 3; i++) {
        if (!j.lact[i]) continue;
        float wr = dot(Bb.w - A.w, j.lax[i]);
        float old = j.lAcc[i], nw;
        if (j.lact[i] > 0) nw = std::min(old + (-j.lB[i] - wr) * j.lM[i], 0.f);
        else nw = std::max(old + (j.lB[i] - wr) * j.lM[i], 0.f);
        float dli = nw - old; j.lAcc[i] = nw;
        A.w -= A.invIw(j.lax[i] * dli); Bb.w += Bb.invIw(j.lax[i] * dli);
    }
    // bone connection (ball-socket)
    V3 cd = (Bb.v + cross(Bb.w, j.rb)) - (A.v + cross(A.w, j.ra));
    V3 lam = m3mul(j.Kinv, -cd - j.bias);
    A.v -= lam * A.im; A.w -= A.invIw(cross(j.ra, lam));
    Bb.v += lam * Bb.im; Bb.w += Bb.invIw(cross(j.rb, lam));
    j.accL += lam;
}
static Joint g_grabJ[2];  // grab welds between a hand and what it holds
static const float HAND_KL = 35.f, HAND_FMAX = 350.f, HAND_KA = 30.f, HAND_TMAX = 25.f;  // hand muscle strength (two hands ~ body weight)
static void solve(float h) {
    for (auto& c : W.cts) {
        Body& A = W.B[c.a];
        Body* Bp = c.b >= 0 ? &W.B[c.b] : nullptr;
        c.ra = c.p - A.x;
        c.rb = Bp ? c.p - Bp->x : V3();
        c.t1 = norm(cross(c.n, fabsf(c.n.y) < 0.9f ? V3(0, 1, 0) : V3(1, 0, 0)));
        c.t2 = cross(c.n, c.t1);
        auto K = [&](V3 dir) {
            float k = A.im + dot(dir, cross(A.invIw(cross(c.ra, dir)), c.ra));
            if (Bp) k += Bp->im + dot(dir, cross(Bp->invIw(cross(c.rb, dir)), c.rb));
            return k;
        };
        c.kn = K(c.n); c.kt1 = K(c.t1); c.kt2 = K(c.t2);
        c.mu = sqrtf(A.mu * (Bp ? Bp->mu : GROUND_MU));
        c.bias = std::min(0.25f / h * std::max(c.d - 0.003f, 0.f), 2.0f);
        float e = std::max(A.rest, Bp ? Bp->rest : 0.f);
        if (e > 0) {  // bounce: aim for a separating speed proportional to the impact speed
            V3 vr0 = A.velAt(c.p); if (Bp) vr0 -= Bp->velAt(c.p);
            float vn0 = dot(vr0, c.n);
            if (vn0 < -0.4f) c.bias = std::max(c.bias, -e * vn0);
        }
        c.jn = c.jt1 = c.jt2 = 0;
        auto wi = g_wsContacts ? g_warm.find(c.key) : g_warm.end();
        if (wi != g_warm.end()) {
            float sc = 0.95f * h / std::max(1e-6f, wi->second.h);
            c.jn = wi->second.jn * sc;
            float lim = c.mu * c.jn;
            c.jt1 = clampf(wi->second.jt1 * sc, -lim, lim); c.jt2 = clampf(wi->second.jt2 * sc, -lim, lim);
            V3 J = c.n * c.jn + c.t1 * c.jt1 + c.t2 * c.jt2;
            A.impulse(J, c.p); if (Bp) Bp->impulse(-J, c.p);
        }
    }
    // torsional friction: a flat contact patch resists spinning about the ground normal (point contacts can't)
    static std::vector<int> spinBody, spinCt, spinStart; static std::vector<float> spinAcc, spinM;
    spinBody.clear(); spinAcc.clear(); spinM.clear(); spinCt.clear(); spinStart.clear();
    for (size_t ci = 0; ci < W.cts.size(); ci++) {
        const Ct& c = W.cts[ci];
        if (c.b != -1 || W.B[c.a].iI.y == 0) continue;
        if (std::find(spinBody.begin(), spinBody.end(), c.a) != spinBody.end()) continue;
        spinBody.push_back(c.a); spinAcc.push_back(0);
        spinM.push_back(1.f / std::max(1e-6f, W.B[c.a].invIw(V3(0, 1, 0)).y));
        spinStart.push_back((int)spinCt.size());
        for (size_t cj = ci; cj < W.cts.size(); cj++) if (W.cts[cj].a == c.a && W.cts[cj].b == -1) spinCt.push_back((int)cj);
    }
    spinStart.push_back((int)spinCt.size());
    auto jointOn = [](const Joint& j) { return W.B[j.a].alive && W.B[j.b].alive; };
    for (auto& j : g_joints) if (jointOn(j)) prepJoint(j, h);
    for (int k = 0; k < 2; k++) if (W.grab[k] >= 0 && jointOn(g_grabJ[k])) prepJoint(g_grabJ[k], h);
    Body& P = W.B[W.player];
    for (int k = 0; k < 2; k++) {
        if (!W.hActive[k]) continue;
        Body& H = W.B[W.hand[k]];
        W.hMlin[k] = 1.f / (H.im + P.im);
        W.hTv[k] = W.hTgtV[k] + (W.hTgt[k] - H.x) * HAND_KL;
        W.hTw[k] = qToRotVec(qmul(W.hTgtQ[k], conj(H.q))) * HAND_KA;
        W.hAccL[k] = W.hAccA[k] = V3();
    }
    for (int it = 0; it < 16; it++) {
        for (auto& j : g_joints) if (jointOn(j)) iterJoint(j);
        for (int k = 0; k < 2; k++) if (W.grab[k] >= 0 && jointOn(g_grabJ[k])) iterJoint(g_grabJ[k]);
        // hand muscles: pull each hand toward its controller; the reaction pushes/pulls your body
        for (int k = 0; k < 2; k++) {
            if (!W.hActive[k]) continue;
            Body& H = W.B[W.hand[k]];
            V3 dl = (W.hTv[k] - (H.v - P.v)) * W.hMlin[k];
            V3 na = W.hAccL[k] + dl;
            float nl = len(na), lim = HAND_FMAX * h;
            if (nl > lim) na = na * (lim / nl);
            dl = na - W.hAccL[k]; W.hAccL[k] = na;
            H.v += dl * H.im; P.v -= dl * P.im;
            V3 e[3] = {{1, 0, 0}, {0, 1, 0}, {0, 0, 1}}, mc[3];
            for (int i = 0; i < 3; i++) mc[i] = H.invIw(e[i]);
            V3 da = m3mul(m3inv(m3cols(mc[0], mc[1], mc[2])), W.hTw[k] - H.w);
            V3 naa = W.hAccA[k] + da;
            float nal = len(naa), lima = HAND_TMAX * h;
            if (nal > lima) naa = naa * (lima / nal);
            da = naa - W.hAccA[k]; W.hAccA[k] = naa;
            H.w += H.invIw(da);
        }
        for (auto& c : W.cts) {
            Body& A = W.B[c.a];
            Body* Bp = c.b >= 0 ? &W.B[c.b] : nullptr;
            auto relv = [&]() { V3 v = A.velAt(c.p); if (Bp) v -= Bp->velAt(c.p); return v; };
            auto apply = [&](V3 J) { A.impulse(J, c.p); if (Bp) Bp->impulse(-J, c.p); };
            V3 vr = relv();
            float vn = dot(vr, c.n);
            float lam = (-vn + c.bias) / c.kn;
            float nj = std::max(c.jn + lam, 0.f);
            apply(c.n * (nj - c.jn)); c.jn = nj;
            if (c.mu > 0) {
                float lim = c.mu * c.jn;
                vr = relv();
                float l1 = -dot(vr, c.t1) / c.kt1;
                float n1 = clampf(c.jt1 + l1, -lim, lim);
                apply(c.t1 * (n1 - c.jt1)); c.jt1 = n1;
                vr = relv();
                float l2 = -dot(vr, c.t2) / c.kt2;
                float n2 = clampf(c.jt2 + l2, -lim, lim);
                apply(c.t2 * (n2 - c.jt2)); c.jt2 = n2;
            }
        }
        for (size_t si = 0; si < spinBody.size(); si++) {
            Body& B = W.B[spinBody[si]];
            float jnSum = 0;
            for (int k = spinStart[si]; k < spinStart[si + 1]; k++) jnSum += W.cts[spinCt[k]].jn;
            float lim = sqrtf(B.mu * GROUND_MU) * jnSum * 0.05f;  // ~5 cm effective patch radius
            float old = spinAcc[si], nw = clampf(old - B.w.y * spinM[si], -lim, lim);
            spinAcc[si] = nw;
            B.w += B.invIw(V3(0, nw - old, 0));
        }
    }
    g_warm.clear();
    for (auto& c : W.cts) g_warm[c.key] = Warm{c.jn, c.jt1, c.jt2, h};
    for (auto& j : g_joints) { j.prevL = j.accL; j.prevA = j.accA; }
    for (int k = 0; k < 2; k++) if (W.grab[k] >= 0) { g_grabJ[k].prevL = g_grabJ[k].accL; g_grabJ[k].prevA = g_grabJ[k].accA; }
}

// ---------------- Mar's brain: sets muscle targets only (no external forces)
static V3 npcCOM(const Npc& n, V3* vel) {
    V3 c, v; float m = 0;
    for (int i = 0; i < R_COUNT; i++) { const Body& b = W.B[n.rd[i]]; c += b.x * b.mass; v += b.v * b.mass; m += b.mass; }
    if (vel) *vel = v / m;
    return c / m;
}
// Gait/balance tuning, found by searching in a headless simulation of this exact engine
struct Gait {
    // walking (SIMBICON-style foot placement)
    float kLeg = 9.88764477f, hip0 = 0.452962995f, hip1 = -0.0851234719f, cd = 0.f, cv = 0.239942998f, cdl = 0.f, cvl = 0.313633084f, width = 0.f;
    float stepT = 0.150000006f, knee = 1.54377317f, lean = 0.200000003f;
    float swAnk0 = -0.800000012f, swAnk1 = -0.306394249f, stAnk = 0.300000012f, stKnee = 0.241198748f, ankFlat = 0.f, ankMax = 85.2470932f;
    // standing balance (ankle strategy)
    float sk1 = 2.37796402f, sk2 = 2.f, sl1 = 2.15578032f, sl2 = 0.823866308f;
    // stumble / stopping / turning steps
    float recV = 0.17795606f, recOff = 0.122411758f, recHip0 = 0.391987711f, recLean = 0.0603190325f, turnRate = 1.87660003f;
    float stopV = 0.100000001f, stopOff = 0.121127002f;  // when a planted step is this calm, stand still again
    float kStand = 21.5102959f;                 // leg muscle stiffness while standing still
    float recCd = 0.715253353f, recCv = 0.278315425f;      // foot-placement feedback for catch steps (separate from walking)
    float recCdl = 0.f, recCvl = 0.232798994f, recStepT = 0.196803316f;  // catch steps: sideways placement and step timing
    float catchT = 0.8f;                 // catch steps last this long, then Mar walks on (follows you)
};
static Gait g_gait;
static void setJ(Npc& n, int j, int mode, Q t, float maxT) { Joint& jt = g_joints[n.j0 + j]; jt.mode = mode; jt.target = t; jt.maxT = maxT; }

// ---------------- physical get-up: muscle pose targets only (like a humanoid robot's get-up)
// joint order: SPINE, NECK, HIP_L, KNEE_L, ANKLE_L, HIP_R, KNEE_R, ANKLE_R, SH_L, EL_L, SH_R, EL_R
// rotation vectors (parent frame, rest = 0): hip x<0 flex, knee x>0 bend, ankle x<0 toes up,
// spine/neck x>0 bend forward, shoulder x<0 raise forward, elbow x<0 bend; left z<0 = outward
enum { G_REST, G_ROLLA, G_ROLLB, G_ROLLC, G_HANDS, G_PUSH, G_KNEES, G_FOOT, G_HALF, G_STAND, G_COUNT };
struct GPhase { float dur, blend; V3 rv[12]; float maxT[12]; };
static const float GT_STRONG[12] = {300, 60, 320, 300, 150, 320, 300, 150, 150, 120, 150, 120};
static GPhase g_phase[G_COUNT] = {
    {0, 0, {}, {}},
    // roll: guSide +1 rolls onto the right side and over (right side goes down); mirrored for -1
    // A: plant the left foot (knee up), right arm overhead out of the way
    {1.362f, 0.419f, {{-0.137f, -0.379f, 0.158f}, {0.800f, 0.319f, 0.031f}, {-0.652f, 0.406f, -0.191f}, {0.421f, -0.140f, 0.015f}, {-0.401f, -0.033f, 0.000f}, {-0.269f, -0.015f, 0.180f}, {0.000f, 0.150f, 0.017f}, {0.900f, -0.250f, -0.048f}, {-0.556f, 0.000f, -1.042f}, {-0.846f, 0.000f, -0.057f}, {-3.100f, -0.249f, 0.836f}, {-0.116f, -0.877f, 0.000f}}, {}},
    // B: push off the left foot and press the left hand into the ground, spine twists right
    {1.274f, 0.050f, {{-0.005f, 0.553f, 0.203f}, {0.676f, -0.015f, -0.265f}, {0.402f, -0.094f, -0.190f}, {2.458f, -0.068f, -0.009f}, {0.143f, 0.073f, -0.131f}, {0.500f, -0.362f, -0.128f}, {0.000f, 0.023f, -0.050f}, {-0.392f, 0.135f, 0.250f}, {0.900f, -0.527f, 0.088f}, {-1.462f, 0.247f, 0.010f}, {-3.100f, -0.375f, -0.502f}, {-0.514f, 0.000f, 0.065f}}, {}},
    // C: reach the left arm and leg across to fall onto the front
    {2.500f, 0.755f, {{-0.127f, 0.187f, 0.221f}, {-0.529f, 1.100f, -0.368f}, {-1.335f, 0.449f, 0.213f}, {2.600f, -0.037f, -0.041f}, {-0.239f, 0.012f, 0.051f}, {-0.206f, -0.048f, -0.350f}, {1.477f, -0.150f, -0.019f}, {-0.600f, 0.263f, -0.191f}, {0.750f, 0.066f, 0.576f}, {-1.413f, 0.766f, 0.022f}, {-1.550f, 0.916f, 1.818f}, {-0.967f, -1.300f, 0.100f}}, {}},
    // hands under shoulders
    {1.256f, 0.651f, {{-0.233f, 0.147f, 0.180f}, {0.123f, -1.100f, 0.117f}, {0.500f, -0.192f, -0.479f}, {2.030f, -0.039f, -0.009f}, {0.064f, -0.070f, -0.109f}, {0.500f, -0.115f, 0.065f}, {1.562f, 0.012f, 0.000f}, {0.185f, 0.000f, 0.350f}, {-2.421f, 0.171f, 0.600f}, {-2.263f, 0.043f, 0.100f}, {-0.087f, -0.131f, 1.788f}, {0.000f, -0.296f, 0.057f}}, {}},
    // push up
    {0.200f, 0.805f, {{-0.500f, -0.445f, -0.341f}, {-0.024f, 0.736f, -0.047f}, {0.500f, -0.600f, -0.239f}, {1.266f, -0.017f, -0.039f}, {0.316f, -0.238f, -0.099f}, {0.500f, -0.259f, -0.258f}, {0.710f, 0.102f, -0.014f}, {0.207f, -0.048f, 0.000f}, {-3.100f, -0.462f, 0.238f}, {-0.739f, 0.297f, -0.041f}, {0.067f, -0.650f, 0.316f}, {-0.162f, 0.364f, 0.000f}}, {}},
    // knees under: hands and knees
    {0.688f, 0.539f, {{0.500f, 0.000f, 0.000f}, {-0.185f, 0.000f, 0.000f}, {-2.193f, 0.000f, -0.120f}, {1.854f, 0.000f, 0.000f}, {0.726f, 0.000f, 0.251f}, {-1.700f, 0.000f, 0.111f}, {1.958f, 0.009f, -0.052f}, {0.643f, 0.000f, 0.000f}, {-1.749f, -0.111f, -0.250f}, {-0.097f, 0.242f, 0.000f}, {-1.500f, 0.000f, 0.250f}, {-0.455f, -0.056f, -0.017f}}, {}},
    // left foot forward between the hands (shin points down to the floor: knee ~ hip - pi/2)
    {0.987f, 0.050f, {{0.443f, -0.004f, 0.211f}, {-0.565f, -0.051f, -0.207f}, {-2.300f, 0.093f, -0.150f}, {0.603f, 0.031f, 0.001f}, {-0.075f, -0.014f, 0.000f}, {-1.600f, -0.190f, 0.200f}, {2.004f, 0.000f, 0.091f}, {-0.600f, -0.095f, -0.247f}, {-1.839f, 0.362f, -0.979f}, {-0.095f, -0.677f, -0.082f}, {-2.418f, 0.474f, 0.431f}, {0.000f, 0.327f, -0.059f}}, {}},
    // rise to a half-kneel
    {0.394f, 0.063f, {{0.030f, -0.464f, 0.211f}, {-0.271f, 0.287f, 0.256f}, {-2.062f, 0.357f, 0.042f}, {2.192f, -0.018f, 0.057f}, {-0.281f, -0.052f, -0.007f}, {-0.950f, -0.103f, 0.221f}, {1.965f, 0.094f, 0.059f}, {0.900f, -0.062f, 0.000f}, {-1.544f, 0.639f, -0.640f}, {-0.500f, 0.133f, 0.015f}, {-0.974f, 0.832f, 0.823f}, {0.000f, 0.000f, 0.005f}}, {}},
    // stand up
    {0.200f, 0.077f, {{-0.209f, -0.328f, -0.024f}, {0.354f, 1.100f, 0.098f}, {-0.362f, 0.044f, 0.000f}, {0.133f, 0.012f, -0.038f}, {-0.269f, 0.000f, 0.000f}, {0.100f, 0.000f, -0.081f}, {0.555f, 0.016f, 0.000f}, {0.658f, 0.150f, 0.072f}, {-0.291f, 0.000f, -0.022f}, {-0.542f, 0.310f, 0.000f}, {-0.574f, 0.303f, 0.062f}, {-0.457f, 0.000f, -0.071f}}, {}},
};
static V3 jointRV(const Npc& n, int j) { const Joint& jt = g_joints[n.j0 + j]; return qToRotVec(qmul(conj(W.B[jt.a].q), W.B[jt.b].q)); }
static void guStart(Npc& n, int phase) {
    n.gu = phase; n.guT = 0;
    for (int j = 0; j < 12; j++) n.guFrom[j] = jointRV(n, j);
}
static V3 guTarget(const Npc& n, int phase, int j) {
    // mirror a right roll into a left roll: swap sides and reflect (x, -y, -z)
    static const int mirror[12] = {0, 1, 5, 6, 7, 2, 3, 4, 10, 11, 8, 9};
    if (phase >= G_ROLLA && phase <= G_ROLLC && n.guSide < 0) { V3 r = g_phase[phase].rv[mirror[j]]; return V3(r.x, -r.y, -r.z); }
    return g_phase[phase].rv[j];
}
static void guFail(Npc& n) { n.gu = G_REST; n.guT = 0; n.restT = 0; n.guTries++; }
static void npcBrain(Npc& N, float h) {
    const Gait& g = g_gait;
    Body& pel = W.B[N.rd[R_PELVIS]];
    Body& tor = W.B[N.rd[R_TORSO]];
    V3 vc; V3 com = npcCOM(N, &vc);
    float torsoUp = qrot(tor.q, V3(0, 1, 0)).y;
    // ---- knocked down -> limp ragdoll; recovers once stood back up (e.g. by you)
    if (!N.limp && (pel.x.y < 0.62f || torsoUp < 0.55f)) { N.limp = true; N.limpT = 0; N.upT = 0; N.gu = G_REST; N.guT = 0; N.restT = 0; N.guTries = 0; }
    if (N.limp) {
        N.limpT += h;
        auto standUp = [&]() {
            N.limp = false; N.walking = false; N.recover = false; N.gu = G_REST; N.settleT = 2.5f;
            V3 f = qrot(pel.q, V3(0, 0, 1));
            N.heading = atan2f(f.x, f.z);
        };
        // stood back up by someone (e.g. you) -> balance again
        if (N.limpT > 1.f && pel.x.y > 0.85f && torsoUp > 0.9f && N.footDown[0] && N.footDown[1]) N.upT += h; else N.upT = 0;
        if (N.upT > 0.4f) { standUp(); return; }
        for (int j = 0; j < 12; j++) g_joints[N.j0 + j].k = 9.f;
        V3 chest = qrot(tor.q, V3(0, 0, 1)), rgt = qrot(tor.q, V3(1, 0, 0));
        if (N.gu == G_REST) {
            for (int j = 0; j < 12; j++) setJ(N, j, J_REL, Q(), 6.f);  // floppy
            N.restT = (len(vc) < 0.25f) ? N.restT + h : 0.f;
            float wait = N.guTries == 0 ? 1.2f : 0.8f;
            if (N.limpT > 1.0f && N.restT > wait) {
                if (chest.y < -0.3f) guStart(N, G_HANDS);  // mostly face down: push up straight away
                else {
                    // keep rolling the way the body already leans: right side lower -> roll right (+1)
                    N.guSide = chest.y > 0.5f ? (N.guTries % 2 ? -1 : 1) : (rgt.y < 0 ? 1 : -1);
                    guStart(N, G_ROLLA);
                }
            }
            return;
        }
        // run the current get-up phase: blend from the measured pose into the phase's muscle targets
        N.guT += h;
        const GPhase& ph = g_phase[N.gu];
        float u = smooth(N.guT / std::max(0.05f, ph.blend));
        for (int j = 0; j < 12; j++) setJ(N, j, J_REL, qFromRotVec(lerp(N.guFrom[j], guTarget(N, N.gu, j), u)), GT_STRONG[j]);
        // standing up and steady? hand over to the balance controller now, before the rise overshoots
        if (N.gu == G_STAND && pel.x.y > 0.84f && torsoUp > 0.85f && len(vc) < 0.6f) { standUp(); return; }
        if (N.gu >= G_ROLLA && N.gu <= G_ROLLC) {
            if (N.gu > G_ROLLA && chest.y < -0.4f) guStart(N, G_HANDS);
            else if (N.guT > ph.dur) { if (N.gu == G_ROLLC) guFail(N); else guStart(N, N.gu + 1); }
        } else if (N.guT > ph.dur) {
            if (N.gu <= G_KNEES && chest.y > 0.3f) guFail(N);          // flipped back over
            else if (N.gu == G_STAND) { if (pel.x.y > 0.8f && torsoUp > 0.8f) standUp(); else guFail(N); }
            else guStart(N, N.gu + 1);
        }
        return;
    }
    // ---- decide what to do: walk to you, stumble-step, stop, turn, or stand
    const Body& P = W.B[W.player];
    V3 toP = P.x - com; toP.y = 0;
    float dist = len(toP);
    V3 vh(vc.x, 0, vc.z);
    float speed = len(vh);
    V3 fc = (W.B[N.rd[R_FOOT_L]].x + W.B[N.rd[R_FOOT_R]].x) * 0.5f;
    V3 off = com - fc; off.y = 0;
    float desired = atan2f(toP.x, toP.z);
    // close to you while walking: pace around you at ~2.3 m instead of walking into you
    if (N.walking && !N.recover && dist < 2.7f) desired += N.orbitSide * (PI / 2 - clampf((dist - 2.3f) * 1.5f, -0.6f, 0.6f));
    float dh = remainderf(desired - N.heading, 2 * PI);
    bool late = (N.gait % 2) == 1;
    N.settleT = std::max(0.f, N.settleT - h);
    bool mayWalk = N.settleT <= 0;
    if (!N.walking) {
        if (dist > 3.2f && mayWalk) { N.walking = true; N.recover = false; N.gait = 0; N.gaitT = 0; }
        else {
            float twist = std::max(fabsf(remainderf(yawOf(W.B[N.rd[R_FOOT_L]].q) - N.heading, 2 * PI)), fabsf(remainderf(yawOf(W.B[N.rd[R_FOOT_R]].q) - N.heading, 2 * PI)));
            // hysteresis: starting to step needs more disturbance than the calm level at which stepping stops
            float trigV = std::max(g.recV, g.stopV * 1.3f), trigOff = std::max(g.recOff, g.stopOff * 1.3f);
            if (speed > trigV || len(off) > trigOff || fabsf(dh) > 0.8f || twist > 0.45f) {
                // catch yourself: first step with the leg on the side the body is moving toward (0 = left, 2 = right)
                V3 rgtH(cosf(N.heading), 0, -sinf(N.heading));
                float lat = dot(vc, rgtH) + 2.f * dot(off, rgtH);
                N.walking = true; N.recover = true; N.gait = lat > 0 ? 2 : 0; N.gaitT = 0; N.calmT = 0; N.recT = 0;
            }
        }
    } else if (N.recover) {
        if (dist > 3.2f && mayWalk) N.recover = false;
        // (stopping is decided the moment a step lands; see the stepping code below)
    }
    // catch steps done: walk on (follow / pace around you) - braking to a dead stop topples this gait
    if (N.walking && N.recover && N.recT > g.catchT && mayWalk) N.recover = false;
    float rate = N.walking ? g.turnRate * (N.recover ? 0.6f : 1.f) : 0.f;
    N.heading += clampf(dh, -rate * h, rate * h);
    Q Hq = qaxis(V3(0, 1, 0), N.heading);
    V3 fwd(sinf(N.heading), 0, cosf(N.heading)), right(cosf(N.heading), 0, -sinf(N.heading));
    // upper body: arms hang with a slight bend and swing while walking
    float armSw = 0;
    if (N.walking) armSw = sinf((N.gait < 2 ? 0.f : PI) + N.gaitT * 3.f) * 0.3f;
    setJ(N, J_SH_L, J_REL, qmul(qaxis(V3(0, 0, 1), -0.08f), qaxis(V3(1, 0, 0), -armSw)), 60);
    setJ(N, J_SH_R, J_REL, qmul(qaxis(V3(0, 0, 1), 0.08f), qaxis(V3(1, 0, 0), armSw)), 60);
    setJ(N, J_EL_L, J_REL, qaxis(V3(1, 0, 0), -0.3f), 40);
    setJ(N, J_EL_R, J_REL, qaxis(V3(1, 0, 0), -0.3f), 40);
    setJ(N, J_SPINE, J_REL, Q(), 300);
    setJ(N, J_NECK, J_REL, Q(), 60);
    for (int k : {J_HIP_L, J_HIP_R, J_KNEE_L, J_KNEE_R, J_ANKLE_L, J_ANKLE_R}) g_joints[N.j0 + k].k = N.walking ? g.kLeg : g.kStand;
    bool goal = N.walking && !N.recover;
    if (N.recover) N.recT += h;
    Q pelvisDes = qmul(Hq, qaxis(V3(1, 0, 0), N.walking ? (goal ? g.lean : g.recLean) : 0.02f));
    if (!N.walking) {
        // ---- standing balance: hips hold the pelvis upright, ankles tilt the shins to keep the COM over the feet
        float dz = dot(off, fwd), dx = dot(off, right), vz = dot(vc, fwd), vx = dot(vc, right);
        float lean = clampf(-(g.sk1 * dz + g.sk2 * vz), -0.35f, 0.35f);
        float side = clampf(g.sl1 * dx + g.sl2 * vx, -0.3f, 0.3f);
        Q shinDes = qmul(Hq, qmul(qaxis(V3(0, 0, 1), side), qaxis(V3(1, 0, 0), lean)));
        setJ(N, J_HIP_L, J_DRIVE_PARENT, pelvisDes, 300);
        setJ(N, J_HIP_R, J_DRIVE_PARENT, pelvisDes, 300);
        setJ(N, J_KNEE_L, J_REL, qaxis(V3(1, 0, 0), 0.08f), 250);
        setJ(N, J_KNEE_R, J_REL, qaxis(V3(1, 0, 0), 0.08f), 250);
        setJ(N, J_ANKLE_L, J_DRIVE_PARENT, shinDes, 150);
        setJ(N, J_ANKLE_R, J_DRIVE_PARENT, shinDes, 150);
        return;
    }
    // ---- stepping (SIMBICON-style): swing leg placement with balance feedback, stance hip holds the torso
    N.gaitT += h;
    int sw = N.gait < 2 ? 0 : 1;   // 0 = left leg swinging
    int st = 1 - sw;
    bool early = (N.gait % 2) == 0;
    if (early && N.gaitT > (goal ? g.stepT : g.recStepT)) { N.gait++; N.gaitT = 0; early = false; }
    else if (!early && ((N.footDown[sw] && N.gaitT > 0.05f) || N.gaitT > 0.5f)) {
        // a step just landed: if the body is slow and centred over the feet, stand still again
        if (N.recover && N.footDown[sw] && speed < g.stopV && len(off) < g.stopOff && fabsf(dh) < 0.35f) { N.walking = false; N.recover = false; return; }
        N.gait = (N.gait + 1) % 4; N.gaitT = 0; sw = 1 - sw; st = 1 - st; early = true;
    }
    int hipS = sw ? J_HIP_R : J_HIP_L, kneeS = sw ? J_KNEE_R : J_KNEE_L, ankS = sw ? J_ANKLE_R : J_ANKLE_L;
    int hipT = st ? J_HIP_R : J_HIP_L, kneeT = st ? J_KNEE_R : J_KNEE_L, ankT = st ? J_ANKLE_R : J_ANKLE_L;
    const Body& stFoot = W.B[N.rd[st ? R_FOOT_R : R_FOOT_L]];
    V3 d = com - stFoot.x;
    float dz = dot(d, fwd), dx = dot(d, right), vz = dot(vc, fwd), vx = dot(vc, right);
    float swHip = (early ? (goal ? g.hip0 : g.recHip0) : g.hip1) + (goal ? g.cd * dz + g.cv * vz : g.recCd * dz + g.recCv * vz);
    float swLat = clampf(goal ? g.cdl * dx + g.cvl * vx : g.recCdl * dx + g.recCvl * vx, -0.4f, 0.4f) + (sw ? g.width : -g.width);
    Q thighDes = qmul(Hq, qmul(qaxis(V3(0, 0, 1), swLat), qaxis(V3(1, 0, 0), -clampf(swHip, -0.6f, 1.0f))));
    setJ(N, hipS, J_WORLD_CHILD, thighDes, 300);
    setJ(N, hipT, J_DRIVE_PARENT, pelvisDes, 300);
    setJ(N, kneeS, J_REL, qaxis(V3(1, 0, 0), early ? g.knee : 0.05f), 250);
    setJ(N, kneeT, J_REL, qaxis(V3(1, 0, 0), g.stKnee), 250);
    setJ(N, ankS, J_REL, qaxis(V3(1, 0, 0), early ? g.swAnk0 : g.swAnk1), 150);
    if (g.ankFlat > 0.5f) setJ(N, ankT, J_WORLD_CHILD, qaxis(V3(0, 1, 0), yawOf(stFoot.q)), g.ankMax);  // keep stance foot flat
    else setJ(N, ankT, J_REL, qaxis(V3(1, 0, 0), g.stAnk), g.ankMax);
}

static void stepWorld(float h, float frac0, float frac1, float frameDt) {
    Body& P = W.B[W.player];
    // gravity
    if (W.gravity)
        for (size_t i = 0; i < W.B.size(); i++) {
            Body& b = W.B[i];
            if (!b.alive || b.im == 0) continue;
            if (b.kind != K_HAND || W.hActive[i - W.hand[0]]) b.v.y -= 9.81f * h;
        }
    for (auto& n : W.npcs) if (n.alive) npcBrain(n, h);
    // physics walking: the ball is accelerated by force toward the desired velocity
    {
        V3 vh(P.v.x, 0, P.v.z);
        V3 dv = W.moveVel - vh;
        float a = W.grounded ? 18.f : 4.f;
        float md = a * h;
        if (len(dv) > md) dv = norm(dv) * md;
        P.v += dv;
        if (W.jumpReq && W.grounded) { P.v.y = 4.6f; W.jumpReq = false; W.grounded = false; }
    }
    // hands: real bodies; the solver's hand muscles pull them toward the controllers
    for (int k = 0; k < 2; k++) {
        Body& H = W.B[W.hand[k]];
        if (!W.handOn[k]) { W.hActive[k] = false; W.grab[k] = -1; H.x = P.x; H.v = P.v; H.w = V3(); continue; }
        V3 off = lerp(W.handOffPrev[k], W.handOffCur[k], frac1);
        W.hTgt[k] = P.x + off;
        W.hTgtV[k] = (W.handOffCur[k] - W.handOffPrev[k]) / std::max(frameDt, 1e-3f);
        W.hTgtQ[k] = W.handQ[k];
        if (!W.hActive[k] || len(H.x - W.hTgt[k]) > 0.8f) {  // (re)appear at the controller; snap back if stuck far away
            H.x = W.hTgt[k]; H.q = W.handQ[k]; H.v = P.v + W.hTgtV[k]; H.w = V3();
            W.grab[k] = -1;
        }
        W.hActive[k] = true;
    }
    genContacts();
    solve(h);
    // grounded?
    W.grounded = false;
    for (auto& n : W.npcs) n.footDown[0] = n.footDown[1] = false;
    for (auto& c : W.cts) {
        if (c.jn <= 0) continue;
        int ow = W.B[c.a].owner;
        if (c.b == -1 && ow >= 0) {
            Npc& n = W.npcs[ow];
            if (c.a == n.rd[R_FOOT_L]) n.footDown[0] = true;
            if (c.a == n.rd[R_FOOT_R]) n.footDown[1] = true;
        }
        if (c.a == W.player && c.n.y > 0.55f) W.grounded = true;
        if (c.b == W.player && -c.n.y > 0.55f) W.grounded = true;
    }
    // integrate
    for (size_t i = 0; i < W.B.size(); i++) {
        Body& b = W.B[i];
        if (!b.alive || b.im == 0) continue;
        if (b.kind == K_HAND && !W.hActive[i - W.hand[0]]) continue;
        b.v = b.v * (1.f / (1.f + 0.05f * h));
        b.w = b.w * (1.f / (1.f + 0.4f * h));
        b.x += b.v * h;
        if (b.iI.x > 0) {
            Q dq{b.w.x * h * 0.5f, b.w.y * h * 0.5f, b.w.z * h * 0.5f, 0};
            Q r = qmul(dq, b.q);
            b.q = qnorm(Q{b.q.x + r.x, b.q.y + r.y, b.q.z + r.z, b.q.w + r.w});
        }
    }
}

// ============================================================ NPC "Mar" model (original design, drawn from its physics bodies)
static void npcPart(const Body& n, V3 local, V3 half, Col c, float emit = 0, float spec = 0.2f) {
    addBox(n.x + qrot(n.q, local), n.q, half, c, emit, spec);
}
static void drawNpc(const Npc& nn) {
    Col suit{0.20f, 0.21f, 0.24f}, suit2{0.27f, 0.28f, 0.31f}, shell{0.90f, 0.91f, 0.93f}, cyan{0.1f, 0.9f, 1.0f}, dark{0.08f, 0.08f, 0.09f};
    auto B = [&](int i) -> const Body& { return W.B[nn.rd[i]]; };
    const Body &pel = B(R_PELVIS), &tor = B(R_TORSO), &head = B(R_HEAD);
    npcPart(pel, V3(), V3(0.15f, 0.08f, 0.10f), suit);
    npcPart(pel, V3(0, 0.07f, 0), V3(0.155f, 0.018f, 0.105f), dark);           // belt
    npcPart(tor, V3(), V3(0.17f, 0.20f, 0.11f), suit2);
    npcPart(tor, V3(0, 0.05f, 0.015f), V3(0.145f, 0.12f, 0.105f), shell, 0, 0.5f);  // chest plate
    npcPart(tor, V3(0, 0.05f, 0.122f), V3(0.11f, 0.011f, 0.003f), cyan, 0.9f);    // chest light strip
    npcPart(tor, V3(0, -0.02f, -0.12f), V3(0.12f, 0.14f, 0.025f), dark);          // back pack
    npcPart(tor, V3(0.2f, 0.15f, 0), V3(0.055f, 0.045f, 0.065f), shell, 0, 0.5f); // shoulder pads
    npcPart(tor, V3(-0.2f, 0.15f, 0), V3(0.055f, 0.045f, 0.065f), shell, 0, 0.5f);
    npcPart(head, V3(0, -0.14f, 0), V3(0.045f, 0.03f, 0.045f), dark);            // neck
    npcPart(head, V3(), V3(0.10f, 0.12f, 0.11f), shell, 0, 0.6f);
    npcPart(head, V3(0, 0.02f, 0.107f), V3(0.085f, 0.036f, 0.008f), dark);       // visor frame
    npcPart(head, V3(0, 0.02f, 0.113f), V3(0.072f, 0.025f, 0.004f), cyan, 0.95f); // visor glow
    npcPart(head, V3(0.103f, 0, 0), V3(0.008f, 0.05f, 0.05f), dark);             // ear pods
    npcPart(head, V3(-0.103f, 0, 0), V3(0.008f, 0.05f, 0.05f), dark);
    for (int s = 0; s < 2; s++) {
        const Body &th = B(s ? R_THIGH_R : R_THIGH_L), &sh = B(s ? R_SHIN_R : R_SHIN_L), &ft = B(s ? R_FOOT_R : R_FOOT_L);
        const Body &ua = B(s ? R_UARM_R : R_UARM_L), &fa = B(s ? R_FARM_R : R_FARM_L);
        npcPart(th, V3(), V3(0.065f, 0.21f, 0.07f), suit);
        npcPart(sh, V3(), V3(0.055f, 0.19f, 0.06f), suit2);
        npcPart(sh, V3(0, 0.19f, 0.01f), V3(0.062f, 0.035f, 0.062f), dark);        // knee pad
        npcPart(ft, V3(), V3(0.05f, 0.03f, 0.12f), dark);
        npcPart(ft, V3(0, 0.031f, 0.05f), V3(0.045f, 0.003f, 0.06f), cyan, 0.6f);  // shoe light
        npcPart(ua, V3(), V3(0.045f, 0.13f, 0.05f), suit2);
        npcPart(fa, V3(), V3(0.04f, 0.13f, 0.045f), suit);
        npcPart(fa, V3(0, 0.13f, 0), V3(0.046f, 0.028f, 0.05f), dark);              // elbow pad
        npcPart(fa, V3(0, -0.17f, 0), V3(0.03f, 0.045f, 0.04f), shell, 0, 0.4f);    // hand
    }
    V3 sp = (pel.x + tor.x) * 0.5f; sp.y = 0.004f;
    add(&R.disc, sp, Q(), V3(0.75f, 1, 0.75f), {0, 0, 0}, 0.25f, 1, 0, F_TRANS);
}

static void drawCrate(const Body& b) {
    float h = 0.22f;
    addBox(b.x, b.q, V3(h, h, h) * 0.985f, {0.96f, 0.55f, 0.16f}, 0, 0.12f);
    for (int ax = 0; ax < 3; ax++)
        for (int s1 = -1; s1 <= 1; s1 += 2)
            for (int s2 = -1; s2 <= 1; s2 += 2) {
                V3 c, he;
                if (ax == 0) { c = V3(0, s1 * h, s2 * h); he = V3(h, 0.025f, 0.025f); }
                if (ax == 1) { c = V3(s1 * h, 0, s2 * h); he = V3(0.025f, h, 0.025f); }
                if (ax == 2) { c = V3(s1 * h, s2 * h, 0); he = V3(0.025f, 0.025f, h); }
                c = c * 0.94f;
                addBox(b.x + qrot(b.q, c), b.q, he, {0.55f, 0.28f, 0.07f}, 0, 0.05f);
            }
    V3 sp = b.x; sp.y = 0.003f;
    float hgt = std::max(0.f, b.x.y - h);
    add(&R.disc, sp, Q(), V3(0.75f + hgt * 0.4f, 1, 0.75f + hgt * 0.4f), {0, 0, 0}, std::max(0.03f, 0.28f - hgt * 0.15f), 1, 0, F_TRANS);
}

// ============================================================ game
enum Phase { BOOT, MENU, FADE, PLAY };
struct HandIn {
    bool gripValid = false, aimValid = false;
    V3 gripP, aimP; Q gripQ, aimQ;
    float trigger = 0, squeeze = 0, sx = 0, sy = 0;
    bool primary = false, secondary = false, stickClick = false, menu = false;
};
struct Game {
    Phase phase = BOOT; double t = 0; float phaseT = 0; bool worldSpawned = false;
    float rigYaw = 0; V3 rigPos; bool yawInit = false;
    V3 headLocal, prevHeadLocal; Q headLocalQ; bool headValid = false;
    float headH = 1.55f;
    int moveMode = 0; float toastT = -10;
    bool pMenu = false, pStick = false, pTrig[2] = {false, false}, pSec[2] = {false, false};
    bool turnLatch = false;
    float pSqz[2] = {0, 0};
    std::vector<V3> titlePx, playPx, modeA, modeB;
    std::vector<V3> scatter;
    bool hover = false;
    Q ballVis;
    V3 handWorld[2]; Q handWorldQ[2];
    V3 aimWorld[2]; Q aimWorldQ[2];
    float beamLen[2] = {4, 4};
    // marSpawner: which hand holds it, where it points, the preview, spawn flashes
    int gunHand = -1; bool pGunTrig = false, pGunSec = false;
    bool aimOk = false; V3 aimO, aimP, aimN; int aimBody = -2;
    bool pvValid = false; V3 pvPos; Q pvQ;
    std::vector<V3> spawnTxt[5];
    struct Flash { V3 p, n; float t; bool ok; };
    std::vector<Flash> flashes;
} G;

static const float TITLE_Z = -2.4f;

// ---------------- the marSpawner: point, pull the trigger, and a physics object appears there
static const char* SPAWN_NAMES[] = {"CRATE", "BALL", "PLANK", "MAR", "REMOVE"};
enum { SP_CRATE, SP_BALL, SP_PLANK, SP_MAR, SP_REMOVE, SP_COUNT };
struct RayHit { float t; V3 p, n; int body; };
static bool rayCast(V3 o, V3 d, float maxT, RayHit& hit, int ignore) {
    hit.t = maxT; hit.body = -2; bool any = false;
    if (d.y < -1e-4f) { float t = -o.y / d.y; if (t > 0 && t < hit.t) { hit.t = t; hit.p = o + d * t; hit.n = V3(0, 1, 0); hit.body = -1; any = true; } }
    for (int i = 0; i < (int)W.B.size(); i++) {
        const Body& b = W.B[i];
        if (!b.alive || i == ignore || b.kind == K_PLAYER || b.kind == K_HAND) continue;
        for (auto& sp : b.sph) {
            V3 c = b.x + sp.o, oc = o - c;
            float bq = dot(oc, d), cq = dot(oc, oc) - sp.r * sp.r, disc = bq * bq - cq;
            if (disc < 0) continue;
            float t = -bq - sqrtf(disc);
            if (t > 0 && t < hit.t) { hit.t = t; hit.p = o + d * t; hit.n = norm(hit.p - c); hit.body = i; any = true; }
        }
        for (auto& bx : b.boxes) {
            V3 bc = b.x + qrot(b.q, bx.c); Q ci = conj(b.q);
            V3 lo = qrot(ci, o - bc), ld = qrot(ci, d);
            float oo[3] = {lo.x, lo.y, lo.z}, dd[3] = {ld.x, ld.y, ld.z}, hh[3] = {bx.h.x, bx.h.y, bx.h.z};
            float tmin = -1e9f, tmax = 1e9f, sgn = 0; int axis = -1; bool miss = false;
            for (int a = 0; a < 3; a++) {
                if (fabsf(dd[a]) < 1e-8f) { if (fabsf(oo[a]) > hh[a]) { miss = true; break; } continue; }
                float t1 = (-hh[a] - oo[a]) / dd[a], t2 = (hh[a] - oo[a]) / dd[a], s1 = -1;
                if (t1 > t2) { std::swap(t1, t2); s1 = 1; }
                if (t1 > tmin) { tmin = t1; axis = a; sgn = s1; }
                tmax = std::min(tmax, t2);
                if (tmin > tmax) { miss = true; break; }
            }
            if (miss || axis < 0 || tmin <= 0 || tmin >= hit.t) continue;
            V3 nl(axis == 0 ? sgn : 0, axis == 1 ? sgn : 0, axis == 2 ? sgn : 0);
            hit.t = tmin; hit.p = o + d * tmin; hit.n = qrot(b.q, nl); hit.body = i; any = true;
        }
    }
    return any;
}
static void gunUpdate(HandIn in[2], float dt) {
    for (auto& f : G.flashes) f.t += dt;
    while (!G.flashes.empty() && G.flashes.front().t > 0.45f) G.flashes.erase(G.flashes.begin());
    G.aimOk = false; G.pvValid = false; G.aimBody = -2;
    if (W.gun < 0) { G.gunHand = -1; return; }
    W.spawnCool = std::max(0.f, W.spawnCool - dt);
    int hk = W.grab[0] == W.gun ? 0 : W.grab[1] == W.gun ? 1 : -1;
    G.gunHand = hk;
    if (hk < 0) {
        const Body& gun = W.B[W.gun];
        if (gun.x.y < -3 || len(gun.x - W.B[W.player].x) > 30) placeGunOnPedestal();  // lost it? back on its stand
        G.pGunTrig = false; G.pGunSec = false;
        return;
    }
    bool sec = in[hk].secondary;  // B / Y on the hand holding it: next item
    if (sec && !G.pGunSec) W.spawnSel = (W.spawnSel + 1) % SP_COUNT;
    G.pGunSec = sec;
    const Body& gun = W.B[W.gun];
    V3 o = gun.x + qrot(gun.q, GUN_MUZZLE), d = norm(qrot(gun.q, V3(0, 0, -1)));
    G.aimO = o;
    RayHit hit;
    if (!rayCast(o, d, 18.f, hit, W.gun)) { G.aimP = o + d * 18.f; G.pGunTrig = in[hk].trigger > 0.6f; return; }
    G.aimOk = true; G.aimP = hit.p; G.aimN = hit.n; G.aimBody = hit.body;
    float yaw = atan2f(d.x, d.z);                       // props face where you point
    V3 toP = W.B[W.player].x - hit.p; float face = atan2f(toP.x, toP.z);  // a new Mar faces you
    switch (W.spawnSel) {
    case SP_CRATE: G.pvPos = hit.p + hit.n * 0.235f; G.pvQ = qaxis(V3(0, 1, 0), yaw); G.pvValid = true; break;
    case SP_BALL: G.pvPos = hit.p + hit.n * (BALL_R + 0.01f); G.pvQ = Q(); G.pvValid = true; break;
    case SP_PLANK: G.pvPos = hit.p + hit.n * (hit.n.y > 0.7f ? 0.04f : 0.62f); G.pvQ = qaxis(V3(0, 1, 0), yaw); G.pvValid = true; break;
    case SP_MAR: G.pvPos = hit.p + V3(0, 0.01f, 0); G.pvQ = qaxis(V3(0, 1, 0), face); G.pvValid = hit.n.y > 0.7f; break;  // needs a floor
    case SP_REMOVE: {
        int b = hit.body;
        G.pvValid = b >= 0 && (W.B[b].kind == K_CRATE || W.B[b].kind == K_BALL || W.B[b].kind == K_NPC);
    } break;
    }
    bool trig = in[hk].trigger > 0.6f;
    if (trig && !G.pGunTrig && W.spawnCool <= 0) {
        bool ok = G.pvValid;
        V3 at = G.pvPos, n = G.aimN; int target = G.aimBody, sel = W.spawnSel;
        if (ok) {
            int props = 0, mars = 0;
            for (auto& b : W.B) if (b.alive && (b.item == IT_CRATE || b.item == IT_BALL || b.item == IT_PLANK)) props++;
            for (auto& m : W.npcs) if (m.alive) mars++;
            switch (sel) {  // (these may grow W.B: no Body references are used after this point)
            case SP_CRATE: ok = props < 60; if (ok) spawnCrate(at, yaw); break;
            case SP_BALL: ok = props < 60; if (ok) spawnBall(at); break;
            case SP_PLANK: ok = props < 60; if (ok) spawnPlank(at, yaw); break;
            case SP_MAR: ok = mars < 6; if (ok) spawnNpc(at, face); break;
            case SP_REMOVE: at = G.aimP; if (W.B[target].kind == K_NPC) despawnNpc(W.B[target].owner); else despawnBody(target); break;
            }
        }
        G.flashes.push_back({ok ? at : G.aimP, n, 0.f, ok});
        W.spawnCool = 0.25f;
    }
    G.pGunTrig = trig;
}

static void gameInit() {
    for (int i = 0; i < SP_COUNT; i++) G.spawnTxt[i] = buildText(SPAWN_NAMES[i]);
    G.titlePx = buildText("marPhysics 1");
    G.playPx = buildText("PLAY");
    G.modeA = buildText("MOVE: THUMBSTICKS");
    G.modeB = buildText("MOVE: HOLD A / X");
    unsigned s = 1234567;
    auto rnd = [&]() { s = s * 1103515245u + 12345u; return ((s >> 8) & 0xFFFF) / 65535.f; };
    for (size_t i = 0; i < G.titlePx.size(); i++) {
        V3 d(rnd() * 2 - 1, rnd() * 2 - 1, rnd() * 2 - 1);
        G.scatter.push_back(norm(d) * (0.4f + rnd() * 0.6f));
    }
    resetWorld(false);
}

static V3 titleCenter(int which) { return which == 0 ? V3(0, G.headH + 0.05f, TITLE_Z) : V3(0, G.headH + 0.42f, TITLE_Z); }
static V3 buttonCenter() { return V3(0, G.headH - 0.1f, TITLE_Z + 0.03f); }
static const V3 BUTTON_HALF(0.30f, 0.10f, 0.025f);

static bool rayBox(V3 o, V3 d, V3 c, V3 h, float& tHit) {
    float tmin = 0, tmax = 1e9f;
    float oc[3] = {o.x - c.x, o.y - c.y, o.z - c.z}, dd[3] = {d.x, d.y, d.z}, hh[3] = {h.x, h.y, h.z};
    for (int i = 0; i < 3; i++) {
        if (fabsf(dd[i]) < 1e-6f) { if (fabsf(oc[i]) > hh[i]) return false; continue; }
        float t1 = (-hh[i] - oc[i]) / dd[i], t2 = (hh[i] - oc[i]) / dd[i];
        if (t1 > t2) std::swap(t1, t2);
        tmin = std::max(tmin, t1); tmax = std::min(tmax, t2);
        if (tmin > tmax) return false;
    }
    tHit = tmin;
    return true;
}

static void spawnWorld() {
    resetWorld(true);
    W.gravity = true;
    G.worldSpawned = true;
}

static void gameUpdate(float dt, HandIn in[2]) {
    G.t += dt; G.phaseT += dt;
    Body& P = W.B[W.player];

    if (G.headValid && !G.yawInit) {
        G.rigYaw = -yawOf(G.headLocalQ);
        G.headH = clampf(G.headLocal.y, 1.0f, 2.0f);
        G.prevHeadLocal = G.headLocal;
        G.yawInit = true;
    }
    // room-scale: real head movement moves the body ball
    if (G.headValid) {
        V3 d = G.headLocal - G.prevHeadLocal; d.y = 0;
        V3 wd = rotY(G.rigYaw, d);
        if (G.phase == PLAY && len(wd) < 0.5f) P.x += wd;
        G.prevHeadLocal = G.headLocal;
    }
    // snap turn (right stick)
    {
        float sx = in[1].sx;
        if (!G.turnLatch && fabsf(sx) > 0.7f) { G.rigYaw += sx > 0 ? -PI / 6 : PI / 6; G.turnLatch = true; }
        if (fabsf(sx) < 0.3f) G.turnLatch = false;
    }
    // ≡ menu button (3 lines) toggles movement mode. Left stick click does the same as a fallback.
    {
        bool m = in[0].menu, sc = in[0].stickClick;
        if ((m && !G.pMenu) || (sc && !G.pStick)) { G.moveMode ^= 1; G.toastT = (float)G.t; }
        G.pMenu = m; G.pStick = sc;
    }
    V3 headW = V3(P.x.x, P.x.y - PLAYER_R + G.headLocal.y, P.x.z);
    float headYawW = yawOf(G.headLocalQ) + G.rigYaw;
    V3 fwd(-sinf(headYawW), 0, -cosf(headYawW)), right(cosf(headYawW), 0, -sinf(headYawW));

    // locomotion intent
    W.moveVel = V3();
    if (G.phase == PLAY) {
        if (G.moveMode == 0) {
            float sx = in[0].sx, sy = in[0].sy;
            float m = sqrtf(sx * sx + sy * sy);
            if (m > 0.12f) W.moveVel = (fwd * sy + right * sx) * (3.2f * std::min(1.f, m));
        } else {
            if (in[0].primary || in[1].primary) W.moveVel = fwd * 3.0f;
        }
        bool jumpNow = (in[0].secondary && !G.pSec[0] && G.gunHand != 0) || (in[1].secondary && !G.pSec[1] && G.gunHand != 1);
        if (jumpNow) W.jumpReq = true;
    }
    G.pSec[0] = in[0].secondary; G.pSec[1] = in[1].secondary;

    // hands: offsets from the body ball
    V3 Rh = rotY(G.rigYaw, G.headLocal);
    for (int k = 0; k < 2; k++) {
        W.handOffPrev[k] = W.handOffCur[k];
        W.handOn[k] = in[k].gripValid;
        if (in[k].gripValid) {
            V3 lc = in[k].gripP + qrot(in[k].gripQ, V3(0, -0.005f, 0.01f));
            W.handOffCur[k] = rotY(G.rigYaw, lc) - V3(Rh.x, PLAYER_R, Rh.z);
            W.handQ[k] = qmul(qaxis(V3(0, 1, 0), G.rigYaw), in[k].gripQ);
        }
        if (len(W.handOffCur[k] - W.handOffPrev[k]) > 0.5f) W.handOffPrev[k] = W.handOffCur[k];
    }

    // grabbing (grip buttons)
    if (G.phase == PLAY && G.worldSpawned) {
        for (int k = 0; k < 2; k++) {
            float s = in[k].squeeze;
            if (s > 0.55f && G.pSqz[k] <= 0.55f && W.grab[k] < 0 && W.hActive[k]) {
                Body& H = W.B[W.hand[k]];
                float best = 0.07f; int bi = -1;
                for (int i = 0; i < (int)W.B.size(); i++) {
                    Body& b = W.B[i];
                    if (!b.alive || (b.kind != K_NPC && b.kind != K_CRATE && b.kind != K_BALL && b.kind != K_TOOL)) continue;
                    for (auto& bx : b.boxes) { V3 cl; float d = boxDistance(H.x, b, bx, cl); if (d < best) { best = d; bi = i; } }
                    for (auto& sp : b.sph) { float d = std::max(0.f, len(H.x - (b.x + sp.o)) - sp.r); if (d < best) { best = d; bi = i; } }
                }
                if (bi >= 0) {  // weld: ball joint at the hand + orientation lock, holds the object where it is
                    Body& Bb = W.B[bi];
                    if (bi == W.gun) {  // the spawner settles into your grip, barrel along your controller's pointing direction
                        Q rel = in[k].aimValid ? qmul(conj(in[k].gripQ), in[k].aimQ) : Q();
                        Bb.q = qmul(H.q, rel);
                        Bb.x = H.x - qrot(Bb.q, GUN_GRIP);
                        Bb.v = H.v; Bb.w = H.w;
                    }
                    Joint& j = g_grabJ[k];
                    j = Joint();
                    j.a = W.hand[k]; j.b = bi;
                    j.la = V3(); j.lb = qrot(conj(Bb.q), H.x - Bb.x);
                    j.mode = J_REL; j.target = qmul(conj(H.q), Bb.q);
                    j.maxT = 120; j.k = 30;
                    j.lo = V3(-9, -9, -9); j.hi = V3(9, 9, 9);
                    W.grab[k] = bi;
                }
            }
            if (s < 0.4f && W.grab[k] >= 0) { W.ignoreBody[k] = W.grab[k]; W.ignoreT[k] = 0.5f; W.grab[k] = -1; }
            W.ignoreT[k] = std::max(0.f, W.ignoreT[k] - dt);
            G.pSqz[k] = s;
        }
    }

    // phases
    if (G.phase == BOOT && G.t > 3.8) { G.phase = MENU; G.phaseT = 0; }
    G.hover = false;
    if (G.phase == BOOT || G.phase == MENU) {
        for (int k = 0; k < 2; k++) {
            G.beamLen[k] = 4.f;
            if (!in[k].aimValid) continue;
            V3 o = P.x + rotY(G.rigYaw, in[k].aimP) - V3(Rh.x, PLAYER_R, Rh.z);
            Q q = qmul(qaxis(V3(0, 1, 0), G.rigYaw), in[k].aimQ);
            G.aimWorld[k] = o; G.aimWorldQ[k] = q;
            float th;
            if (G.t > 3.5 && rayBox(o, qrot(q, V3(0, 0, -1)), buttonCenter(), BUTTON_HALF, th)) {
                G.hover = true; G.beamLen[k] = th;
                bool tr = in[k].trigger > 0.6f;
                if (tr && !G.pTrig[k] && G.phase == MENU) { G.phase = FADE; G.phaseT = 0; }
            }
        }
    }
    for (int k = 0; k < 2; k++) G.pTrig[k] = in[k].trigger > 0.6f;
    if (G.phase == FADE) {
        if (G.phaseT > 0.45f && !G.worldSpawned) spawnWorld();
        if (G.phaseT > 1.0f) { G.phase = PLAY; G.phaseT = 0; }
    }

    // physics
    if (G.worldSpawned) {
        const int N = std::max(1, std::min(8, (int)ceilf(dt / (1.f / 240.f))));
        float h = dt / N;
        for (int s = 0; s < N; s++) stepWorld(h, (float)s / N, (float)(s + 1) / N, dt);
        if (P.x.y < -30) { P.x = V3(0, 2, 0); P.v = V3(); }
    } else {
        P.x = V3(0, PLAYER_R + 0.02f * sinf((float)G.t * 1.3f), 0);  // floating in the void
    }
    if (G.phase == PLAY && G.worldSpawned) gunUpdate(in, dt);
    // rolling ball visual
    {
        V3 vh(P.v.x, 0, P.v.z);
        float sp = len(vh);
        if (sp > 1e-3f) G.ballVis = qnorm(qmul(qaxis(cross(V3(0, 1, 0), vh), sp * dt / PLAYER_R), G.ballVis));
    }
    // rig follows the ball
    Rh = rotY(G.rigYaw, G.headLocal);
    G.rigPos = V3(P.x.x - Rh.x, P.x.y - PLAYER_R, P.x.z - Rh.z);
    for (int k = 0; k < 2; k++) {
        if (G.worldSpawned && W.hActive[k]) { G.handWorld[k] = W.B[W.hand[k]].x; G.handWorldQ[k] = W.B[W.hand[k]].q; }
        else { G.handWorld[k] = P.x + W.handOffCur[k]; G.handWorldQ[k] = W.handQ[k]; }
        if (in[k].aimValid) {
            G.aimWorld[k] = G.rigPos + rotY(G.rigYaw, in[k].aimP);
            G.aimWorldQ[k] = qmul(qaxis(V3(0, 1, 0), G.rigYaw), in[k].aimQ);
        }
    }
}

// ---------------- drawing the marSpawner and what it makes
static Q qFromTo(V3 a, V3 b) {  // rotation taking direction a onto direction b
    V3 ax = cross(a, b); float s = len(ax), c = dot(a, b);
    if (s < 1e-6f) return c > 0 ? Q() : qaxis(fabsf(a.x) < 0.9f ? cross(a, V3(1, 0, 0)) : cross(a, V3(0, 1, 0)), PI);
    return qaxis(ax / s, atan2f(s, c));
}
static void shadowAt(V3 x, float r, float lift) {
    float a = std::max(0.03f, 0.28f - lift * 0.15f);
    add(&R.disc, V3(x.x, 0.003f, x.z), Q(), V3(r + lift * 0.3f, 1, r + lift * 0.3f), {0, 0, 0}, a, 1, 0, F_TRANS);
}
static void gunPart(const Body& g, V3 c, V3 h, Col col, float emit = 0, float spec = 0.3f, Q lq = Q()) {
    addBox(g.x + qrot(g.q, c), qmul(g.q, lq), h, col, emit, spec);
}
static void drawGun(const Body& g, int sel, bool held) {
    Col white{0.93f, 0.94f, 0.96f}, dark{0.13f, 0.13f, 0.15f}, cyan{0.1f, 0.9f, 1.0f};
    gunPart(g, V3(0, 0, -0.02f), V3(0.028f, 0.04f, 0.11f), white, 0, 0.5f);                          // body
    gunPart(g, V3(0, 0.043f, -0.03f), V3(0.018f, 0.005f, 0.085f), dark);                              // top rail
    gunPart(g, GUN_GRIP, V3(0.021f, 0.045f, 0.024f), dark, 0, 0.2f, qaxis(V3(1, 0, 0), 0.22f));       // grip
    gunPart(g, V3(0, -0.032f, 0.005f), V3(0.006f, 0.012f, 0.008f), cyan, 0.8f);                       // trigger
    gunPart(g, V3(0.0285f, 0.005f, -0.03f), V3(0.0012f, 0.007f, 0.08f), cyan, 0.9f);                  // light strips
    gunPart(g, V3(-0.0285f, 0.005f, -0.03f), V3(0.0012f, 0.007f, 0.08f), cyan, 0.9f);
    Q bq = qmul(g.q, qaxis(V3(1, 0, 0), PI / 2));  // cylinders along the barrel
    add(&R.cyl, g.x + qrot(g.q, V3(0, 0.005f, -0.155f)), bq, V3(0.04f, 0.05f, 0.04f), dark, 1, 0, 0.4f);                  // barrel
    add(&R.cyl, g.x + qrot(g.q, V3(0, 0.005f, -0.182f)), bq, V3(0.052f, 0.012f, 0.052f), cyan, 1, held ? 1.f : 0.6f, 0.3f); // emitter ring
    add(&R.cyl, g.x + qrot(g.q, V3(0, 0.005f, -0.188f)), bq, V3(0.026f, 0.006f, 0.026f), {1, 1, 1}, 1, 1.f);              // emitter core
    gunPart(g, V3(0, 0.008f, 0.091f), V3(0.027f, 0.022f, 0.002f), dark, 0, 0.6f);                     // screen
    drawText(G.spawnTxt[sel], g.x + qrot(g.q, V3(0, 0.008f, 0.0935f)), g.q, 0.0014f, cyan, 1);        // selected item
}
static void drawPedestal(const Body& p) {
    V3 h = p.boxes[0].h;
    addBox(p.x, p.q, h * 0.99f, {0.80f, 0.82f, 0.86f}, 0, 0.3f);
    addBox(p.x + V3(0, h.y - 0.01f, 0), p.q, V3(h.x + 0.02f, 0.012f, h.z + 0.02f), {0.95f, 0.96f, 0.97f}, 0, 0.4f);
    addBox(p.x + V3(0, h.y - 0.027f, 0), p.q, V3(h.x + 0.021f, 0.004f, h.z + 0.021f), {0.1f, 0.9f, 1.0f}, 0.9f);
    addBox(p.x + V3(0, -h.y + 0.01f, 0), p.q, V3(h.x + 0.04f, 0.01f, h.z + 0.04f), {0.18f, 0.18f, 0.2f});
    shadowAt(p.x, 0.5f, 0);
}
static void drawBall(const Body& b) {
    add(&R.sphere, b.x, b.q, V3(1, 1, 1) * (BALL_R * 2), {0.98f, 0.36f, 0.22f}, 1, 0, 0.5f);
    add(&R.cyl, b.x, b.q, V3(BALL_R * 2.02f, 0.03f, BALL_R * 2.02f), {0.97f, 0.97f, 0.97f}, 1, 0, 0.4f);  // stripe shows it rolling
    shadowAt(b.x, 0.3f, std::max(0.f, b.x.y - BALL_R));
}
static void drawPlank(const Body& b) {
    V3 h = b.boxes[0].h; Col wood{0.86f, 0.68f, 0.45f}, grain{0.66f, 0.49f, 0.30f};
    addBox(b.x, b.q, h, wood, 0, 0.15f);
    addBox(b.x + qrot(b.q, V3(h.x - 0.006f, 0, 0)), b.q, V3(0.007f, h.y * 1.02f, h.z * 1.02f), grain);
    addBox(b.x + qrot(b.q, V3(-h.x + 0.006f, 0, 0)), b.q, V3(0.007f, h.y * 1.02f, h.z * 1.02f), grain);
    addBox(b.x + qrot(b.q, V3(0, h.y, 0.045f)), b.q, V3(h.x * 0.97f, 0.002f, 0.004f), grain);
    addBox(b.x + qrot(b.q, V3(0, h.y, -0.045f)), b.q, V3(h.x * 0.97f, 0.002f, 0.004f), grain);
    shadowAt(b.x, 0.9f, std::max(0.f, b.x.y - 0.03f));
}
static void drawSpawnerFx() {
    for (auto& f : G.flashes) {  // a ring of light where something appeared (red: nothing happened)
        float u = f.t / 0.45f, r = 0.2f + u * 0.9f;
        Col c = f.ok ? Col{0.2f, 0.95f, 1.f} : Col{1.f, 0.3f, 0.25f};
        add(&R.disc, f.p + f.n * 0.01f, qFromTo(V3(0, 1, 0), f.n), V3(r, 1, r), c, (1 - u) * 0.6f, 1, 0, F_TRANS);
    }
    if (G.gunHand < 0) return;
    Col cyan{0.2f, 0.95f, 1.f}, red{1.f, 0.3f, 0.25f}, pc = G.pvValid ? cyan : red;
    V3 d = G.aimP - G.aimO; float L = len(d);
    if (L > 1e-3f) addBox(G.aimO + d * 0.5f, qFromTo(V3(0, 0, 1), d / L), V3(0.0018f, 0.0018f, L * 0.5f), pc, 1, 0, F_TRANS, 0.55f);  // guide line
    if (!G.aimOk) return;
    add(&R.sphere, G.aimP, Q(), V3(0.03f, 0.03f, 0.03f), pc, 1, 1);
    const float al = 0.28f;
    switch (W.spawnSel) {  // see-through preview of what you'll get
    case SP_CRATE: addBox(G.pvPos, G.pvQ, V3(0.22f, 0.22f, 0.22f), pc, 0.7f, 0, F_TRANS, al); break;
    case SP_BALL: add(&R.sphere, G.pvPos, Q(), V3(1, 1, 1) * (BALL_R * 2), pc, al, 0.7f, 0, F_TRANS); break;
    case SP_PLANK: addBox(G.pvPos, G.pvQ, V3(0.6f, 0.03f, 0.12f), pc, 0.7f, 0, F_TRANS, al); break;
    case SP_MAR:
        for (int i = 0; i < R_COUNT; i++) addBox(G.pvPos + qrot(G.pvQ, NPC_PARTS[i].c), G.pvQ, NPC_PARTS[i].h, pc, 0.7f, 0, F_TRANS, al);
        break;
    case SP_REMOVE:
        if (G.pvValid) {
            auto hl = [&](const Body& b) {
                for (auto& bx : b.boxes) addBox(b.x + qrot(b.q, bx.c), b.q, bx.h * 1.06f, red, 0.7f, 0, F_TRANS, 0.35f);
                for (auto& sp : b.sph) add(&R.sphere, b.x + sp.o, Q(), V3(1, 1, 1) * (sp.r * 2.1f), red, 0.35f, 0.7f, 0, F_TRANS);
            };
            const Body& tb = W.B[G.aimBody];
            if (tb.kind == K_NPC) { const Npc& n = W.npcs[tb.owner]; for (int i = 0; i < R_COUNT; i++) hl(W.B[n.rd[i]]); }
            else hl(tb);
        }
        break;
    }
}
static void buildScene(HandIn in[2]) {
    R.draws.clear();
    bool world = G.worldSpawned;
    if (world) {
        R.clear[0] = 0.25f; R.clear[1] = 0.88f; R.clear[2] = 0.96f;  // cyan sky
        R.sky = V3(0.85f, 0.97f, 1.0f); R.gnd = V3(0.95f, 0.95f, 0.95f);
        R.fog = V3(0.25f, 0.88f, 0.96f); R.fogOn = true;
    } else {
        R.clear[0] = R.clear[1] = R.clear[2] = 0;  // black void
        R.sky = V3(0.75f, 0.75f, 0.8f); R.gnd = V3(0.15f, 0.15f, 0.18f);
        R.fogOn = false;
    }
    Body& P = W.B[W.player];
    // body ball
    add(&R.sphere, P.x, G.ballVis, V3(1, 1, 1) * (PLAYER_R * 2), {0.97f, 0.97f, 0.97f}, 1, 0.05f, 0.35f);
    add(&R.sphere, P.x + qrot(G.ballVis, V3(0, 0, PLAYER_R * 0.98f)), G.ballVis, V3(0.03f, 0.03f, 0.03f), {0.75f, 0.75f, 0.78f}, 1, 0, 0.2f);
    // hands: rectangles shaped like a flat hand
    for (int k = 0; k < 2; k++) {
        if (!in[k].gripValid) continue;
        bool g = W.grab[k] >= 0;
        Col c = g ? Col{0.75f, 0.95f, 1.0f} : Col{0.92f, 0.92f, 0.94f};
        addBox(G.handWorld[k], G.handWorldQ[k], V3(0.018f, 0.045f, 0.09f), c, 0.05f, 0.3f);
    }
    if (world) {
        add(&R.cube, V3(P.x.x, -0.05f, P.x.z), Q(), V3(600, 0.1f, 600), {0.97f, 0.97f, 0.97f}, 1, 0, 0.02f, F_GRID);
        float hb = std::max(0.f, P.x.y - PLAYER_R);
        add(&R.disc, V3(P.x.x, 0.003f, P.x.z), Q(), V3(0.5f + hb * 0.3f, 1, 0.5f + hb * 0.3f), {0, 0, 0}, std::max(0.04f, 0.3f - hb * 0.15f), 1, 0, F_TRANS);
        for (auto& n : W.npcs) if (n.alive) drawNpc(n);
        for (auto& b : W.B) {
            if (!b.alive) continue;
            if (b.item == IT_CRATE) drawCrate(b);
            else if (b.item == IT_PLANK) drawPlank(b);
            else if (b.item == IT_BALL) drawBall(b);
            else if (b.item == IT_PEDESTAL) drawPedestal(b);
            else if (b.item == IT_GUN) drawGun(b, W.spawnSel, G.gunHand >= 0);
        }
        drawSpawnerFx();
    } else {
        // marPhysics 1 title + its animation
        float tt = (float)G.t;
        V3 c0 = titleCenter(0), c1 = titleCenter(1);
        float s0 = 0.026f, s1 = 0.017f;
        float minx = -36, wid = 72;
        for (size_t i = 0; i < G.titlePx.size(); i++) {
            V3 px = G.titlePx[i];
            float delay = 0.4f * (px.x - minx) / wid;
            float u = smooth((tt - 2.0f - delay) / 1.0f);
            float sz = s0 + (s1 - s0) * u;
            float pulse = tt < 2.0f ? (1.f + 0.06f * sinf(tt * 4.f + px.x * 0.3f)) : 1.f;
            V3 pos = lerp(c0 + px * s0, c1 + px * s1, u) + G.scatter[i] * (sinf(PI * u) * 0.7f);
            Q q = qaxis(G.scatter[i], u * 2 * PI);
            float glow = sinf(PI * u);
            Col col{1.f - glow * 0.6f, 1.f, 1.f};
            float fadeIn = smooth(tt / 0.8f);
            addBox(pos, q, V3(sz, sz, sz) * (0.46f * pulse * fadeIn), col, 0.85f, 0.2f);
        }
        float ps = smooth((tt - 2.9f) / 0.6f);
        if (ps > 0) {
            V3 pc(0, G.headH - 0.05f, TITLE_Z - 0.02f);
            addBox(pc, Q(), V3(0.62f * ps, 0.3f * ps, 0.015f), {0.10f, 0.10f, 0.12f}, 0, 0.3f);
            float fw = 0.006f;
            addBox(pc + V3(0, 0.3f * ps, 0.01f), Q(), V3(0.62f * ps, fw, 0.01f), {1, 1, 1}, 1);
            addBox(pc + V3(0, -0.3f * ps, 0.01f), Q(), V3(0.62f * ps, fw, 0.01f), {1, 1, 1}, 1);
            addBox(pc + V3(0.62f * ps, 0, 0.01f), Q(), V3(fw, 0.3f * ps, 0.01f), {1, 1, 1}, 1);
            addBox(pc + V3(-0.62f * ps, 0, 0.01f), Q(), V3(fw, 0.3f * ps, 0.01f), {1, 1, 1}, 1);
        }
        float bs = smooth((tt - 3.2f) / 0.6f);
        if (bs > 0) {
            float hs = G.hover ? 1.06f : 1.f;
            Col bc = G.hover ? Col{0.75f, 0.97f, 1.0f} : Col{0.97f, 0.97f, 0.97f};
            V3 bcen = buttonCenter();
            addBox(bcen, Q(), mulc(BUTTON_HALF, V3(bs, bs, 1)) * hs, bc, 0.6f, 0.3f);
            drawText(G.playPx, bcen + V3(0, 0, BUTTON_HALF.z + 0.006f), Q(), 0.016f * bs * hs, {0.02f, 0.02f, 0.03f}, 1);
        }
        // white pointers
        for (int k = 0; k < 2; k++) {
            if (!in[k].aimValid || G.phase == FADE) continue;
            float L = G.beamLen[k];
            V3 dir = qrot(G.aimWorldQ[k], V3(0, 0, -1));
            addBox(G.aimWorld[k] + dir * (L * 0.5f), G.aimWorldQ[k], V3(0.002f, 0.002f, L * 0.5f), {1, 1, 1}, 1, 0, F_TRANS, 0.85f);
            add(&R.sphere, G.aimWorld[k] + dir * L, Q(), V3(0.018f, 0.018f, 0.018f), {1, 1, 1}, 1, 1);
        }
    }
    // movement mode toast
    float ta = (float)G.t - G.toastT;
    if (ta >= 0 && ta < 2.2f) {
        float a = std::min(1.f, std::min(ta / 0.15f, (2.2f - ta) / 0.4f));
        float yw = yawOf(G.headLocalQ) + G.rigYaw;
        V3 head = G.rigPos + rotY(G.rigYaw, G.headLocal);
        V3 f(-sinf(yw), 0, -cosf(yw));
        V3 pos = head + f * 1.1f - V3(0, 0.22f, 0);
        Q q = qaxis(V3(0, 1, 0), yw);
        auto& txt = G.moveMode == 0 ? G.modeA : G.modeB;
        addBox(pos - f * 0.01f, q, V3(0.36f, 0.05f, 0.004f), {0.05f, 0.05f, 0.06f}, 1, 0, F_OVER, 0.75f * a);
        drawText(txt, pos, q, 0.0068f, {1, 1, 1}, 1, F_OVER, a);
    }
    // white fade between menu and world
    if (G.phase == FADE) {
        float t = G.phaseT;
        float a = t < 0.45f ? t / 0.45f : 1.f - (t - 0.45f) / 0.55f;
        V3 head = G.rigPos + rotY(G.rigYaw, G.headLocal);
        add(&R.sphere, head, Q(), V3(0.6f, 0.6f, 0.6f), {1, 1, 1}, clampf(a, 0, 1), 1, 0, F_OVER);
    }
}

#ifndef MARPHYS_HOST_TEST
// ============================================================ OpenXR plumbing (Android: EGL, Windows: WGL)
#if defined(_WIN32)
typedef XrSwapchainImageOpenGLKHR SwapImg;
#define SWAPIMG_TYPE XR_TYPE_SWAPCHAIN_IMAGE_OPENGL_KHR
#else
typedef XrSwapchainImageOpenGLESKHR SwapImg;
#define SWAPIMG_TYPE XR_TYPE_SWAPCHAIN_IMAGE_OPENGL_ES_KHR
#endif
struct XRState {
    XrInstance inst = XR_NULL_HANDLE; XrSystemId sys = XR_NULL_SYSTEM_ID; XrSession sess = XR_NULL_HANDLE;
    XrSpace stage = XR_NULL_HANDLE, viewSp = XR_NULL_HANDLE;
    XrSwapchain sc[2]; int w[2], h[2];
    std::vector<SwapImg> imgs[2];
    GLuint fbo[2], depth[2];
    XrActionSet aset; XrAction aGrip, aAim, aTrig, aSqz, aStick, aPrim, aSec, aMenu, aStickClick;
    XrPath hand[2]; XrSpace gripSp[2], aimSp[2];
    bool running = false, focused = false, exitReq = false;
    XrSessionState state = XR_SESSION_STATE_UNKNOWN;
#if defined(_WIN32)
    HWND hwnd = nullptr; HDC hdc = nullptr; HGLRC glrc = nullptr; int winW = 960, winH = 540;
#else
    EGLDisplay dpy; EGLConfig cfg; EGLContext ctx; EGLSurface surf;
#endif
    XrTime lastTime = 0;
} X;

static XrPath P_(const char* s) { XrPath p; xrStringToPath(X.inst, s, &p); return p; }
static XrAction mkAction(const char* name, XrActionType type) {
    XrActionCreateInfo ai{XR_TYPE_ACTION_CREATE_INFO};
    ai.actionType = type;
    strcpy(ai.actionName, name); strcpy(ai.localizedActionName, name);
    ai.countSubactionPaths = 2; ai.subactionPaths = X.hand;
    XrAction a; XRC(xrCreateAction(X.aset, &ai, &a));
    return a;
}

#if defined(_WIN32)
static LRESULT CALLBACK wndProc(HWND h, UINT m, WPARAM w, LPARAM l) {
    if (m == WM_CLOSE) { X.exitReq = true; return 0; }
    if (m == WM_SIZE) { X.winW = LOWORD(l); X.winH = HIWORD(l); }
    return DefWindowProcA(h, m, w, l);
}
static bool initContext() {
    HINSTANCE hi = GetModuleHandleA(nullptr);
    WNDCLASSA wc{}; wc.style = CS_OWNDC; wc.lpfnWndProc = wndProc; wc.hInstance = hi;
    wc.hCursor = LoadCursor(nullptr, IDC_ARROW); wc.lpszClassName = "marPhysics1";
    RegisterClassA(&wc);
    RECT r{0, 0, X.winW, X.winH};
    AdjustWindowRect(&r, WS_OVERLAPPEDWINDOW, FALSE);
    X.hwnd = CreateWindowA("marPhysics1", "marPhysics 1 - SteamVR (mirror of left eye)", WS_OVERLAPPEDWINDOW | WS_VISIBLE,
                           CW_USEDEFAULT, CW_USEDEFAULT, r.right - r.left, r.bottom - r.top, nullptr, nullptr, hi, nullptr);
    X.hdc = GetDC(X.hwnd);
    PIXELFORMATDESCRIPTOR pfd{}; pfd.nSize = sizeof(pfd); pfd.nVersion = 1;
    pfd.dwFlags = PFD_DRAW_TO_WINDOW | PFD_SUPPORT_OPENGL | PFD_DOUBLEBUFFER;
    pfd.iPixelType = PFD_TYPE_RGBA; pfd.cColorBits = 32; pfd.cDepthBits = 24;
    SetPixelFormat(X.hdc, ChoosePixelFormat(X.hdc, &pfd), &pfd);
    X.glrc = wglCreateContext(X.hdc);
    if (!X.glrc || !wglMakeCurrent(X.hdc, X.glrc)) { LOG("no GL context"); return false; }
    typedef BOOL(WINAPI * SwapFn)(int);
    if (auto sw = (SwapFn)wglGetProcAddress("wglSwapIntervalEXT")) sw(0);  // never let the mirror window throttle VR
    LOG("GL: %s / %s", (const char*)glGetString(GL_RENDERER), (const char*)glGetString(GL_VERSION));
    return loadGL();
}
#else
static bool initContext() {
    X.dpy = eglGetDisplay(EGL_DEFAULT_DISPLAY);
    eglInitialize(X.dpy, nullptr, nullptr);
    EGLint attr[] = {EGL_RED_SIZE, 8, EGL_GREEN_SIZE, 8, EGL_BLUE_SIZE, 8, EGL_ALPHA_SIZE, 8,
                     EGL_DEPTH_SIZE, 0, EGL_STENCIL_SIZE, 0, EGL_RENDERABLE_TYPE, 0x40 /*ES3*/,
                     EGL_SURFACE_TYPE, EGL_PBUFFER_BIT, EGL_NONE};
    EGLint n = 0;
    if (!eglChooseConfig(X.dpy, attr, &X.cfg, 1, &n) || n == 0) { LOG("no egl config"); return false; }
    EGLint ca[] = {EGL_CONTEXT_CLIENT_VERSION, 3, EGL_NONE};
    X.ctx = eglCreateContext(X.dpy, X.cfg, EGL_NO_CONTEXT, ca);
    EGLint pb[] = {EGL_WIDTH, 16, EGL_HEIGHT, 16, EGL_NONE};
    X.surf = eglCreatePbufferSurface(X.dpy, X.cfg, pb);
    return eglMakeCurrent(X.dpy, X.surf, X.surf, X.ctx) == EGL_TRUE;
}
#endif

#if defined(_WIN32)
// Minimal built-in OpenXR loader: read the active runtime manifest (SteamVR, Meta, WMR...) from the
// registry, load its DLL and negotiate with it directly. This is why the game is a single .exe.
static std::string g_runtimeName;
static bool loadRuntime() {
    std::string json;
    if (const char* env = getenv("XR_RUNTIME_JSON")) json = env;
    if (json.empty()) {
        char buf[2048]; DWORD sz = sizeof(buf);
        if (RegGetValueA(HKEY_LOCAL_MACHINE, "SOFTWARE\\Khronos\\OpenXR\\1", "ActiveRuntime", RRF_RT_REG_SZ, nullptr, buf, &sz) == ERROR_SUCCESS)
            json = buf;
    }
    if (json.empty()) { LOG("no active OpenXR runtime in registry"); return false; }
    LOG("runtime manifest: %s", json.c_str());
    FILE* f = fopen(json.c_str(), "rb");
    if (!f) { LOG("cannot open manifest"); return false; }
    std::string txt; char tmp[4096]; size_t r;
    while ((r = fread(tmp, 1, sizeof(tmp), f)) > 0) txt.append(tmp, r);
    fclose(f);
    auto strField = [&](const char* key) {
        std::string out;
        size_t k = txt.find(std::string("\"") + key + "\"");
        if (k == std::string::npos) return out;
        k = txt.find(':', k); if (k == std::string::npos) return out;
        k = txt.find('"', k); if (k == std::string::npos) return out;
        for (size_t e = k + 1; e < txt.size() && txt[e] != '"'; e++) {
            if (txt[e] == '\\' && e + 1 < txt.size()) e++;
            out += txt[e];
        }
        return out;
    };
    std::string lib = strField("library_path");
    g_runtimeName = strField("name");
    if (lib.empty()) { LOG("manifest has no library_path"); return false; }
    bool absPath = lib.size() > 1 && (lib[1] == ':' || lib[0] == '\\' || lib[0] == '/');
    if (!absPath) { size_t sl = json.find_last_of("\\/"); lib = json.substr(0, sl + 1) + lib; }
    LOG("runtime library: %s", lib.c_str());
    HMODULE m = LoadLibraryExA(lib.c_str(), nullptr, LOAD_WITH_ALTERED_SEARCH_PATH);
    if (!m) { LOG("LoadLibrary failed (%lu)", GetLastError()); return false; }
    auto neg = (PFN_xrNegotiateLoaderRuntimeInterface)(void*)GetProcAddress(m, "xrNegotiateLoaderRuntimeInterface");
    if (!neg) { LOG("runtime has no xrNegotiateLoaderRuntimeInterface"); return false; }
    XrNegotiateLoaderInfo li{};
    li.structType = XR_LOADER_INTERFACE_STRUCT_LOADER_INFO; li.structVersion = XR_LOADER_INFO_STRUCT_VERSION; li.structSize = sizeof(li);
    li.minInterfaceVersion = 1; li.maxInterfaceVersion = XR_CURRENT_LOADER_RUNTIME_VERSION;
    li.minApiVersion = XR_MAKE_VERSION(1, 0, 0); li.maxApiVersion = XR_MAKE_VERSION(1, 0x3ff, 0xfff);
    XrNegotiateRuntimeRequest rr{};
    rr.structType = XR_LOADER_INTERFACE_STRUCT_RUNTIME_REQUEST; rr.structVersion = XR_RUNTIME_INFO_STRUCT_VERSION; rr.structSize = sizeof(rr);
    if (XR_FAILED(neg(&li, &rr)) || !rr.getInstanceProcAddr) { LOG("runtime negotiation failed"); return false; }
    xrGetInstanceProcAddr = rr.getInstanceProcAddr;
    xrGetInstanceProcAddr(XR_NULL_HANDLE, "xrCreateInstance", (PFN_xrVoidFunction*)&xrCreateInstance);
    return xrCreateInstance != nullptr;
}
static void loadXrFunctions(XrInstance inst) {
#define MP_XR_LOAD(n) if (XR_FAILED(xrGetInstanceProcAddr(inst, #n, (PFN_xrVoidFunction*)&n)) || !n) LOG("missing %s", #n);
    MP_XR_FUNCS(MP_XR_LOAD)
}
static bool initXR() {
    if (!loadRuntime()) return false;
    const char* exts[] = {XR_KHR_OPENGL_ENABLE_EXTENSION_NAME};
    XrInstanceCreateInfo ci{XR_TYPE_INSTANCE_CREATE_INFO};
    ci.enabledExtensionCount = 1; ci.enabledExtensionNames = exts;
#else
static bool initXR(android_app* app) {
    PFN_xrInitializeLoaderKHR initLoader = nullptr;
    xrGetInstanceProcAddr(XR_NULL_HANDLE, "xrInitializeLoaderKHR", (PFN_xrVoidFunction*)&initLoader);
    if (initLoader) {
        XrLoaderInitInfoAndroidKHR li{XR_TYPE_LOADER_INIT_INFO_ANDROID_KHR};
        li.applicationVM = app->activity->vm; li.applicationContext = app->activity->clazz;
        initLoader((XrLoaderInitInfoBaseHeaderKHR*)&li);
    }
    const char* exts[] = {XR_KHR_OPENGL_ES_ENABLE_EXTENSION_NAME, XR_KHR_ANDROID_CREATE_INSTANCE_EXTENSION_NAME};
    XrInstanceCreateInfoAndroidKHR ia{XR_TYPE_INSTANCE_CREATE_INFO_ANDROID_KHR};
    ia.applicationVM = app->activity->vm; ia.applicationActivity = app->activity->clazz;
    XrInstanceCreateInfo ci{XR_TYPE_INSTANCE_CREATE_INFO};
    ci.next = &ia;
    ci.enabledExtensionCount = 2; ci.enabledExtensionNames = exts;
#endif
    strcpy(ci.applicationInfo.applicationName, "marPhysics 1");
    strcpy(ci.applicationInfo.engineName, "marPhysics 1");
    ci.applicationInfo.applicationVersion = 1;
    ci.applicationInfo.apiVersion = XR_API_VERSION_1_0;
    if (XR_FAILED(xrCreateInstance(&ci, &X.inst))) { LOG("xrCreateInstance failed"); return false; }
#if defined(_WIN32)
    loadXrFunctions(X.inst);
#endif
    XrSystemGetInfo sg{XR_TYPE_SYSTEM_GET_INFO}; sg.formFactor = XR_FORM_FACTOR_HEAD_MOUNTED_DISPLAY;
    if (XR_FAILED(xrGetSystem(X.inst, &sg, &X.sys))) { LOG("xrGetSystem failed"); return false; }

#if defined(_WIN32)
    PFN_xrGetOpenGLGraphicsRequirementsKHR getReq = nullptr;
    xrGetInstanceProcAddr(X.inst, "xrGetOpenGLGraphicsRequirementsKHR", (PFN_xrVoidFunction*)&getReq);
    XrGraphicsRequirementsOpenGLKHR req{XR_TYPE_GRAPHICS_REQUIREMENTS_OPENGL_KHR};
    if (getReq) getReq(X.inst, X.sys, &req);
    if (!initContext()) return false;
    XrGraphicsBindingOpenGLWin32KHR gb{XR_TYPE_GRAPHICS_BINDING_OPENGL_WIN32_KHR};
    gb.hDC = X.hdc; gb.hGLRC = X.glrc;
#else
    PFN_xrGetOpenGLESGraphicsRequirementsKHR getReq = nullptr;
    xrGetInstanceProcAddr(X.inst, "xrGetOpenGLESGraphicsRequirementsKHR", (PFN_xrVoidFunction*)&getReq);
    XrGraphicsRequirementsOpenGLESKHR req{XR_TYPE_GRAPHICS_REQUIREMENTS_OPENGL_ES_KHR};
    if (getReq) getReq(X.inst, X.sys, &req);
    if (!initContext()) return false;
    XrGraphicsBindingOpenGLESAndroidKHR gb{XR_TYPE_GRAPHICS_BINDING_OPENGL_ES_ANDROID_KHR};
    gb.display = X.dpy; gb.config = X.cfg; gb.context = X.ctx;
#endif
    XrSessionCreateInfo si{XR_TYPE_SESSION_CREATE_INFO}; si.next = &gb; si.systemId = X.sys;
    if (XR_FAILED(xrCreateSession(X.inst, &si, &X.sess))) { LOG("xrCreateSession failed"); return false; }

    // spaces
    uint32_t nsp = 0; xrEnumerateReferenceSpaces(X.sess, 0, &nsp, nullptr);
    std::vector<XrReferenceSpaceType> sps(nsp); xrEnumerateReferenceSpaces(X.sess, nsp, &nsp, sps.data());
    bool hasStage = std::find(sps.begin(), sps.end(), XR_REFERENCE_SPACE_TYPE_STAGE) != sps.end();
    XrReferenceSpaceCreateInfo rs{XR_TYPE_REFERENCE_SPACE_CREATE_INFO};
    rs.poseInReferenceSpace.orientation.w = 1;
    rs.referenceSpaceType = hasStage ? XR_REFERENCE_SPACE_TYPE_STAGE : XR_REFERENCE_SPACE_TYPE_LOCAL;
    if (!hasStage) rs.poseInReferenceSpace.position.y = -1.6f;
    XRC(xrCreateReferenceSpace(X.sess, &rs, &X.stage));
    rs.referenceSpaceType = XR_REFERENCE_SPACE_TYPE_VIEW; rs.poseInReferenceSpace.position.y = 0;
    XRC(xrCreateReferenceSpace(X.sess, &rs, &X.viewSp));

    // swapchains
    uint32_t nv = 0;
    xrEnumerateViewConfigurationViews(X.inst, X.sys, XR_VIEW_CONFIGURATION_TYPE_PRIMARY_STEREO, 0, &nv, nullptr);
    std::vector<XrViewConfigurationView> vcv(nv, {XR_TYPE_VIEW_CONFIGURATION_VIEW});
    xrEnumerateViewConfigurationViews(X.inst, X.sys, XR_VIEW_CONFIGURATION_TYPE_PRIMARY_STEREO, nv, &nv, vcv.data());
    uint32_t nf = 0; xrEnumerateSwapchainFormats(X.sess, 0, &nf, nullptr);
    std::vector<int64_t> fmts(nf); xrEnumerateSwapchainFormats(X.sess, nf, &nf, fmts.data());
    int64_t fmt = GL_RGBA8; R.srgb = false;
    for (auto f : fmts) if (f == GL_SRGB8_ALPHA8) { fmt = f; R.srgb = true; }
    for (int e = 0; e < 2; e++) {
        X.w[e] = vcv[e].recommendedImageRectWidth; X.h[e] = vcv[e].recommendedImageRectHeight;
        XrSwapchainCreateInfo sci{XR_TYPE_SWAPCHAIN_CREATE_INFO};
        sci.usageFlags = XR_SWAPCHAIN_USAGE_COLOR_ATTACHMENT_BIT | XR_SWAPCHAIN_USAGE_SAMPLED_BIT;
        sci.format = fmt; sci.sampleCount = 1; sci.width = X.w[e]; sci.height = X.h[e];
        sci.faceCount = 1; sci.arraySize = 1; sci.mipCount = 1;
        XRC(xrCreateSwapchain(X.sess, &sci, &X.sc[e]));
        uint32_t ni = 0; xrEnumerateSwapchainImages(X.sc[e], 0, &ni, nullptr);
        X.imgs[e].assign(ni, {SWAPIMG_TYPE});
        xrEnumerateSwapchainImages(X.sc[e], ni, &ni, (XrSwapchainImageBaseHeader*)X.imgs[e].data());
        glGenFramebuffers(1, &X.fbo[e]);
        glGenRenderbuffers(1, &X.depth[e]);
        glBindRenderbuffer(GL_RENDERBUFFER, X.depth[e]);
        glRenderbufferStorage(GL_RENDERBUFFER, GL_DEPTH_COMPONENT24, X.w[e], X.h[e]);
    }

    // actions
    XrActionSetCreateInfo as{XR_TYPE_ACTION_SET_CREATE_INFO};
    strcpy(as.actionSetName, "gameplay"); strcpy(as.localizedActionSetName, "Gameplay");
    XRC(xrCreateActionSet(X.inst, &as, &X.aset));
    X.hand[0] = P_("/user/hand/left"); X.hand[1] = P_("/user/hand/right");
    X.aGrip = mkAction("grip_pose", XR_ACTION_TYPE_POSE_INPUT);
    X.aAim = mkAction("aim_pose", XR_ACTION_TYPE_POSE_INPUT);
    X.aTrig = mkAction("trigger", XR_ACTION_TYPE_FLOAT_INPUT);
    X.aSqz = mkAction("squeeze", XR_ACTION_TYPE_FLOAT_INPUT);
    X.aStick = mkAction("thumbstick", XR_ACTION_TYPE_VECTOR2F_INPUT);
    X.aPrim = mkAction("primary", XR_ACTION_TYPE_BOOLEAN_INPUT);
    X.aSec = mkAction("secondary", XR_ACTION_TYPE_BOOLEAN_INPUT);
    X.aMenu = mkAction("menu", XR_ACTION_TYPE_BOOLEAN_INPUT);
    X.aStickClick = mkAction("stick_click", XR_ACTION_TYPE_BOOLEAN_INPUT);
    auto suggest = [&](const char* profile, std::vector<XrActionSuggestedBinding> bb) {
        XrInteractionProfileSuggestedBinding sb{XR_TYPE_INTERACTION_PROFILE_SUGGESTED_BINDING};
        sb.interactionProfile = P_(profile);
        sb.countSuggestedBindings = (uint32_t)bb.size(); sb.suggestedBindings = bb.data();
        XrResult r = xrSuggestInteractionProfileBindings(X.inst, &sb);
        if (XR_FAILED(r)) LOG("bindings for %s rejected (%d)", profile, (int)r);
    };
    // Meta Touch (Quest native, Quest Link / Air Link / Virtual Desktop through SteamVR, Rift)
    suggest("/interaction_profiles/oculus/touch_controller", {
        {X.aGrip, P_("/user/hand/left/input/grip/pose")}, {X.aGrip, P_("/user/hand/right/input/grip/pose")},
        {X.aAim, P_("/user/hand/left/input/aim/pose")}, {X.aAim, P_("/user/hand/right/input/aim/pose")},
        {X.aTrig, P_("/user/hand/left/input/trigger/value")}, {X.aTrig, P_("/user/hand/right/input/trigger/value")},
        {X.aSqz, P_("/user/hand/left/input/squeeze/value")}, {X.aSqz, P_("/user/hand/right/input/squeeze/value")},
        {X.aStick, P_("/user/hand/left/input/thumbstick")}, {X.aStick, P_("/user/hand/right/input/thumbstick")},
        {X.aPrim, P_("/user/hand/left/input/x/click")}, {X.aPrim, P_("/user/hand/right/input/a/click")},
        {X.aSec, P_("/user/hand/left/input/y/click")}, {X.aSec, P_("/user/hand/right/input/b/click")},
        {X.aMenu, P_("/user/hand/left/input/menu/click")},
        {X.aStickClick, P_("/user/hand/left/input/thumbstick/click")}, {X.aStickClick, P_("/user/hand/right/input/thumbstick/click")},
    });
#if defined(_WIN32)
    // Valve Index knuckles: A = primary, B = jump, no menu button -> left stick click switches modes
    suggest("/interaction_profiles/valve/index_controller", {
        {X.aGrip, P_("/user/hand/left/input/grip/pose")}, {X.aGrip, P_("/user/hand/right/input/grip/pose")},
        {X.aAim, P_("/user/hand/left/input/aim/pose")}, {X.aAim, P_("/user/hand/right/input/aim/pose")},
        {X.aTrig, P_("/user/hand/left/input/trigger/value")}, {X.aTrig, P_("/user/hand/right/input/trigger/value")},
        {X.aSqz, P_("/user/hand/left/input/squeeze/value")}, {X.aSqz, P_("/user/hand/right/input/squeeze/value")},
        {X.aStick, P_("/user/hand/left/input/thumbstick")}, {X.aStick, P_("/user/hand/right/input/thumbstick")},
        {X.aPrim, P_("/user/hand/left/input/a/click")}, {X.aPrim, P_("/user/hand/right/input/a/click")},
        {X.aSec, P_("/user/hand/left/input/b/click")}, {X.aSec, P_("/user/hand/right/input/b/click")},
        {X.aStickClick, P_("/user/hand/left/input/thumbstick/click")}, {X.aStickClick, P_("/user/hand/right/input/thumbstick/click")},
    });
    // HTC Vive wands: trackpad = stick, trackpad click = primary, left menu = mode switch, right menu = jump
    suggest("/interaction_profiles/htc/vive_controller", {
        {X.aGrip, P_("/user/hand/left/input/grip/pose")}, {X.aGrip, P_("/user/hand/right/input/grip/pose")},
        {X.aAim, P_("/user/hand/left/input/aim/pose")}, {X.aAim, P_("/user/hand/right/input/aim/pose")},
        {X.aTrig, P_("/user/hand/left/input/trigger/value")}, {X.aTrig, P_("/user/hand/right/input/trigger/value")},
        {X.aSqz, P_("/user/hand/left/input/squeeze/click")}, {X.aSqz, P_("/user/hand/right/input/squeeze/click")},
        {X.aStick, P_("/user/hand/left/input/trackpad")}, {X.aStick, P_("/user/hand/right/input/trackpad")},
        {X.aPrim, P_("/user/hand/left/input/trackpad/click")}, {X.aPrim, P_("/user/hand/right/input/trackpad/click")},
        {X.aMenu, P_("/user/hand/left/input/menu/click")}, {X.aSec, P_("/user/hand/right/input/menu/click")},
    });
    // Windows Mixed Reality controllers
    suggest("/interaction_profiles/microsoft/motion_controller", {
        {X.aGrip, P_("/user/hand/left/input/grip/pose")}, {X.aGrip, P_("/user/hand/right/input/grip/pose")},
        {X.aAim, P_("/user/hand/left/input/aim/pose")}, {X.aAim, P_("/user/hand/right/input/aim/pose")},
        {X.aTrig, P_("/user/hand/left/input/trigger/value")}, {X.aTrig, P_("/user/hand/right/input/trigger/value")},
        {X.aSqz, P_("/user/hand/left/input/squeeze/click")}, {X.aSqz, P_("/user/hand/right/input/squeeze/click")},
        {X.aStick, P_("/user/hand/left/input/thumbstick")}, {X.aStick, P_("/user/hand/right/input/thumbstick")},
        {X.aPrim, P_("/user/hand/left/input/trackpad/click")}, {X.aPrim, P_("/user/hand/right/input/trackpad/click")},
        {X.aSec, P_("/user/hand/right/input/menu/click")}, {X.aMenu, P_("/user/hand/left/input/menu/click")},
        {X.aStickClick, P_("/user/hand/left/input/thumbstick/click")}, {X.aStickClick, P_("/user/hand/right/input/thumbstick/click")},
    });
#endif
    for (int k = 0; k < 2; k++) {
        XrActionSpaceCreateInfo ac{XR_TYPE_ACTION_SPACE_CREATE_INFO};
        ac.poseInActionSpace.orientation.w = 1; ac.subactionPath = X.hand[k];
        ac.action = X.aGrip; XRC(xrCreateActionSpace(X.sess, &ac, &X.gripSp[k]));
        ac.action = X.aAim; XRC(xrCreateActionSpace(X.sess, &ac, &X.aimSp[k]));
    }
    XrSessionActionSetsAttachInfo at{XR_TYPE_SESSION_ACTION_SETS_ATTACH_INFO};
    at.countActionSets = 1; at.actionSets = &X.aset;
    XRC(xrAttachSessionActionSets(X.sess, &at));
    return true;
}

static void pollXREvents() {
    XrEventDataBuffer ev{XR_TYPE_EVENT_DATA_BUFFER};
    while (xrPollEvent(X.inst, &ev) == XR_SUCCESS) {
        if (ev.type == XR_TYPE_EVENT_DATA_SESSION_STATE_CHANGED) {
            auto* s = (XrEventDataSessionStateChanged*)&ev;
            X.state = s->state;
            if (s->state == XR_SESSION_STATE_READY) {
                XrSessionBeginInfo bi{XR_TYPE_SESSION_BEGIN_INFO};
                bi.primaryViewConfigurationType = XR_VIEW_CONFIGURATION_TYPE_PRIMARY_STEREO;
                XRC(xrBeginSession(X.sess, &bi));
                X.running = true;
            } else if (s->state == XR_SESSION_STATE_STOPPING) {
                xrEndSession(X.sess); X.running = false;
            } else if (s->state == XR_SESSION_STATE_EXITING || s->state == XR_SESSION_STATE_LOSS_PENDING) {
                X.exitReq = true;
            }
            X.focused = s->state == XR_SESSION_STATE_FOCUSED;
        } else if (ev.type == XR_TYPE_EVENT_DATA_INSTANCE_LOSS_PENDING) {
            X.exitReq = true;
        } else if (ev.type == XR_TYPE_EVENT_DATA_REFERENCE_SPACE_CHANGE_PENDING) {
            G.yawInit = false;
        }
        ev = {XR_TYPE_EVENT_DATA_BUFFER};
    }
}

static bool locate(XrSpace sp, XrTime t, V3& p, Q& q) {
    XrSpaceLocation l{XR_TYPE_SPACE_LOCATION};
    if (XR_FAILED(xrLocateSpace(sp, X.stage, t, &l))) return false;
    const XrSpaceLocationFlags need = XR_SPACE_LOCATION_POSITION_VALID_BIT | XR_SPACE_LOCATION_ORIENTATION_VALID_BIT;
    if ((l.locationFlags & need) != need) return false;
    p = V3(l.pose.position.x, l.pose.position.y, l.pose.position.z);
    q = Q{l.pose.orientation.x, l.pose.orientation.y, l.pose.orientation.z, l.pose.orientation.w};
    return true;
}

static void readInput(XrTime t, HandIn in[2]) {
    XrActiveActionSet aas{X.aset, XR_NULL_PATH};
    XrActionsSyncInfo sy{XR_TYPE_ACTIONS_SYNC_INFO}; sy.countActiveActionSets = 1; sy.activeActionSets = &aas;
    xrSyncActions(X.sess, &sy);
    for (int k = 0; k < 2; k++) {
        HandIn& h = in[k]; h = HandIn();
        XrActionStateGetInfo gi{XR_TYPE_ACTION_STATE_GET_INFO}; gi.subactionPath = X.hand[k];
        XrActionStateFloat f{XR_TYPE_ACTION_STATE_FLOAT};
        gi.action = X.aTrig; xrGetActionStateFloat(X.sess, &gi, &f); h.trigger = f.isActive ? f.currentState : 0;
        f = {XR_TYPE_ACTION_STATE_FLOAT};
        gi.action = X.aSqz; xrGetActionStateFloat(X.sess, &gi, &f); h.squeeze = f.isActive ? f.currentState : 0;
        XrActionStateVector2f v{XR_TYPE_ACTION_STATE_VECTOR2F};
        gi.action = X.aStick; xrGetActionStateVector2f(X.sess, &gi, &v);
        if (v.isActive) { h.sx = v.currentState.x; h.sy = v.currentState.y; }
        auto B = [&](XrAction a) {
            XrActionStateBoolean s{XR_TYPE_ACTION_STATE_BOOLEAN};
            gi.action = a; xrGetActionStateBoolean(X.sess, &gi, &s);
            return s.isActive && s.currentState;
        };
        h.primary = B(X.aPrim); h.secondary = B(X.aSec); h.stickClick = B(X.aStickClick);
        h.menu = k == 0 ? B(X.aMenu) : false;
        h.gripValid = locate(X.gripSp[k], t, h.gripP, h.gripQ);
        h.aimValid = locate(X.aimSp[k], t, h.aimP, h.aimQ);
    }
}

static void frame() {
    XrFrameWaitInfo wi{XR_TYPE_FRAME_WAIT_INFO};
    XrFrameState fs{XR_TYPE_FRAME_STATE};
    if (XR_FAILED(xrWaitFrame(X.sess, &wi, &fs))) return;
    XrFrameBeginInfo bi{XR_TYPE_FRAME_BEGIN_INFO};
    xrBeginFrame(X.sess, &bi);

    float dt = X.lastTime ? (float)((fs.predictedDisplayTime - X.lastTime) * 1e-9) : 1.f / 72.f;
    dt = clampf(dt, 1.f / 200.f, 1.f / 30.f);
    X.lastTime = fs.predictedDisplayTime;

    HandIn in[2];
    readInput(fs.predictedDisplayTime, in);
    G.headValid = locate(X.viewSp, fs.predictedDisplayTime, G.headLocal, G.headLocalQ);
    gameUpdate(dt, in);

    XrCompositionLayerProjectionView pv[2] = {{XR_TYPE_COMPOSITION_LAYER_PROJECTION_VIEW}, {XR_TYPE_COMPOSITION_LAYER_PROJECTION_VIEW}};
    XrCompositionLayerProjection layer{XR_TYPE_COMPOSITION_LAYER_PROJECTION};
    const XrCompositionLayerBaseHeader* layers[1] = {(XrCompositionLayerBaseHeader*)&layer};
    uint32_t layerCount = 0;

    if (fs.shouldRender) {
        XrView views[2] = {{XR_TYPE_VIEW}, {XR_TYPE_VIEW}};
        XrViewLocateInfo li{XR_TYPE_VIEW_LOCATE_INFO};
        li.viewConfigurationType = XR_VIEW_CONFIGURATION_TYPE_PRIMARY_STEREO;
        li.displayTime = fs.predictedDisplayTime; li.space = X.stage;
        XrViewState vs{XR_TYPE_VIEW_STATE};
        uint32_t vc = 0;
        xrLocateViews(X.sess, &li, &vs, 2, &vc, views);
        buildScene(in);
        Q rigQ = qaxis(V3(0, 1, 0), G.rigYaw);
        for (int e = 0; e < 2; e++) {
            uint32_t idx;
            XrSwapchainImageAcquireInfo ai{XR_TYPE_SWAPCHAIN_IMAGE_ACQUIRE_INFO};
            xrAcquireSwapchainImage(X.sc[e], &ai, &idx);
            XrSwapchainImageWaitInfo wsi{XR_TYPE_SWAPCHAIN_IMAGE_WAIT_INFO}; wsi.timeout = XR_INFINITE_DURATION;
            xrWaitSwapchainImage(X.sc[e], &wsi);
            glBindFramebuffer(GL_FRAMEBUFFER, X.fbo[e]);
            glFramebufferTexture2D(GL_FRAMEBUFFER, GL_COLOR_ATTACHMENT0, GL_TEXTURE_2D, X.imgs[e][idx].image, 0);
            glFramebufferRenderbuffer(GL_FRAMEBUFFER, GL_DEPTH_ATTACHMENT, GL_RENDERBUFFER, X.depth[e]);
            glViewport(0, 0, X.w[e], X.h[e]);
            auto lin = [](float c) { return R.srgb ? powf(c, 2.2f) : c; };
            glClearColor(lin(R.clear[0]), lin(R.clear[1]), lin(R.clear[2]), 1);
            glClear(GL_COLOR_BUFFER_BIT | GL_DEPTH_BUFFER_BIT);
            glDisable(GL_CULL_FACE);
#if defined(_WIN32)
            if (R.srgb) glEnable(GL_FRAMEBUFFER_SRGB);
#endif
            const XrPosef& ep = views[e].pose;
            V3 lp(ep.position.x, ep.position.y, ep.position.z);
            Q lq{ep.orientation.x, ep.orientation.y, ep.orientation.z, ep.orientation.w};
            V3 wp = G.rigPos + qrot(rigQ, lp);
            Q wq = qmul(rigQ, lq);
            M4 VP = mmul(projFov(views[e].fov, 0.03f, 300.f), viewFrom(wp, wq));
            renderEye(VP, wp);
#if defined(_WIN32)
            if (e == 0 && X.winW > 0 && X.winH > 0) {  // mirror the left eye to the desktop window
                float sa = (float)X.w[0] / X.h[0], wa = (float)X.winW / X.winH;
                int sw = X.w[0], sh = X.h[0], sx = 0, sy = 0;
                if (wa > sa) { sh = (int)(sw / wa); sy = (X.h[0] - sh) / 2; } else { sw = (int)(sh * wa); sx = (X.w[0] - sw) / 2; }
                glBindFramebuffer(GL_READ_FRAMEBUFFER, X.fbo[0]);
                glBindFramebuffer(GL_DRAW_FRAMEBUFFER, 0);
                glBlitFramebuffer(sx, sy, sx + sw, sy + sh, 0, 0, X.winW, X.winH, GL_COLOR_BUFFER_BIT, GL_LINEAR);
                glBindFramebuffer(GL_FRAMEBUFFER, X.fbo[0]);
            }
#endif
            glFramebufferTexture2D(GL_FRAMEBUFFER, GL_COLOR_ATTACHMENT0, GL_TEXTURE_2D, 0, 0);
            glBindFramebuffer(GL_FRAMEBUFFER, 0);
            XrSwapchainImageReleaseInfo ri{XR_TYPE_SWAPCHAIN_IMAGE_RELEASE_INFO};
            xrReleaseSwapchainImage(X.sc[e], &ri);
            pv[e].pose = views[e].pose; pv[e].fov = views[e].fov;
            pv[e].subImage.swapchain = X.sc[e];
            pv[e].subImage.imageRect = {{0, 0}, {X.w[e], X.h[e]}};
        }
        layer.space = X.stage; layer.viewCount = 2; layer.views = pv;
        layerCount = 1;
    }
    XrFrameEndInfo ei{XR_TYPE_FRAME_END_INFO};
    ei.displayTime = fs.predictedDisplayTime;
    ei.environmentBlendMode = XR_ENVIRONMENT_BLEND_MODE_OPAQUE;
    ei.layerCount = layerCount; ei.layers = layers;
    xrEndFrame(X.sess, &ei);
#if defined(_WIN32)
    if (fs.shouldRender) SwapBuffers(X.hdc);
#endif
}

#if defined(_WIN32)
int WINAPI WinMain(HINSTANCE, HINSTANCE, LPSTR, int) {
    if (!initXR()) {
        MessageBoxA(nullptr,
                    "Could not start VR.\n\nMake sure your headset is connected, SteamVR is running, and SteamVR is set as the "
                    "OpenXR runtime (SteamVR > Settings > OpenXR > Set SteamVR as OpenXR Runtime).\n\nDetails: marPhysics1.log",
                    "marPhysics 1", MB_ICONERROR);
        return 1;
    }
    initRenderer();
    gameInit();
    while (!X.exitReq) {
        MSG msg;
        while (PeekMessageA(&msg, nullptr, 0, 0, PM_REMOVE)) { TranslateMessage(&msg); DispatchMessageA(&msg); }
        pollXREvents();
        if (X.running) frame();
        else Sleep(50);
    }
    if (X.running) { xrRequestExitSession(X.sess); }
    if (X.sess) xrDestroySession(X.sess);
    if (X.inst) xrDestroyInstance(X.inst);
    return 0;
}
#else
static bool g_resumed = false;
static void onCmd(android_app* app, int32_t cmd) {
    if (cmd == APP_CMD_RESUME) g_resumed = true;
    if (cmd == APP_CMD_PAUSE) g_resumed = false;
    if (cmd == APP_CMD_DESTROY) X.exitReq = true;
}

void android_main(android_app* app) {
    app->onAppCmd = onCmd;
    if (!initXR(app)) { LOG("OpenXR init failed"); ANativeActivity_finish(app->activity); }
    else {
        initRenderer();
        gameInit();
    }
    while (!app->destroyRequested) {
        for (;;) {
            int events; android_poll_source* src = nullptr;
            int timeout = (!g_resumed && !X.running && !app->destroyRequested) ? 250 : 0;
            if (ALooper_pollOnce(timeout, nullptr, &events, (void**)&src) < 0) break;
            if (src) src->process(app, src);
            if (app->destroyRequested) break;
        }
        if (X.inst == XR_NULL_HANDLE) continue;
        pollXREvents();
        if (X.exitReq) { ANativeActivity_finish(app->activity); X.exitReq = false; }
        if (X.running) frame();
    }
    if (X.sess) xrDestroySession(X.sess);
    if (X.inst) xrDestroyInstance(X.inst);
}
#endif  // _WIN32
#endif  // MARPHYS_HOST_TEST
