#import "Menu.h"

#import <UIKit/UIKit.h>
#import <Foundation/Foundation.h>
#import <Metal/Metal.h>
#import <MetalKit/MetalKit.h>
#import <QuartzCore/QuartzCore.h>
#import <dispatch/dispatch.h>

#import "imgui.h"
#import "imgui_impl_metal.h"

#include <math.h>
#include <atomic>
#include <mutex>

static std::recursive_mutex g_imguiMutex;

// =====================================================
// NOVA STATE
// =====================================================

static bool show_wh = false;
static bool show_skeleton = false;
static bool show_aimbot = false;
static bool show_silent = false;
static bool show_fov = true;

static float aim_radius = 35.0f;
static float fov_radius = 25.0f;

static ImVec4 wallhackColor = ImVec4(0.20f, 0.85f, 1.00f, 1.00f);
static ImVec4 skeletonColor = ImVec4(0.70f, 0.35f, 1.00f, 1.00f);
static ImVec4 fovColor = ImVec4(0.35f, 0.75f, 1.00f, 1.00f);

static std::atomic<bool> isMenuOpen(false);
static int selectedTab = 0;

static Menu *sharedMenu = nil;

static ImGuiContext *g_ctx = nullptr;
static bool g_imgui = false;
static bool g_metal = false;

// UIKit writes these values; Metal render thread reads them.
static std::atomic<float> g_touchX(0.0f);
static std::atomic<float> g_touchY(0.0f);
static std::atomic<bool> g_touchDown(false);
static std::atomic<float> g_pendingWheel(0.0f);

// Main-thread-only touch tracking.
static CGPoint g_previousTouchPoint = CGPointZero;
static bool g_touchTracking = false;

// Metal texture retained for the lifetime of the menu.
static id<MTLTexture> g_purpleTexture = nil;

static bool g_texturesAttempted = false;

static ImU32 ColorU32(ImVec4 c, float alpha = 1.0f) {
    return ImGui::ColorConvertFloat4ToU32(
        ImVec4(c.x, c.y, c.z, c.w * alpha)
    );
}

// Пишет в Documents/3.txt, тот же файл, что и Tweak.xm.
static void NovaLog(NSString *message) {
    NSString *documents = NSSearchPathForDirectoriesInDomains(
        NSDocumentDirectory, NSUserDomainMask, YES).firstObject;
    NSString *path = [documents stringByAppendingPathComponent:@"3.txt"];
    FILE *file = fopen(path.fileSystemRepresentation, "a");
    if (file) {
        fprintf(file, "[menu] %s\n", message.UTF8String);
        fclose(file);
    }
    NSLog(@"[NOVA] %@", message);
}

// =====================================================
// DESIGNS
// =====================================================

enum { kPatternNone, kPatternImage, kPatternGrid, kPatternLines, kPatternGradient, kPatternFlow, kPatternStars,
       kPatternPetals, kPatternBubbles, kPatternSnow };

struct Design {
    const char *name;
    ImU32 accent, bg, card, text, muted;
    int pattern;
};

static const Design kDesigns[] = {
    { "Amethyst", IM_COL32(178,124,255,255), IM_COL32(20,11,36,255),    IM_COL32(24,13,44,215),    IM_COL32(244,238,255,255), IM_COL32(184,166,216,255), kPatternImage },
    { "Graphite", IM_COL32(200,200,205,255), IM_COL32(18,18,20,252),    IM_COL32(29,29,32,255),    IM_COL32(236,236,238,255), IM_COL32(135,135,142,255), kPatternStars },
    { "Paper",    IM_COL32(40,40,45,255),    IM_COL32(244,243,240,252), IM_COL32(255,255,255,255), IM_COL32(28,28,32,255),    IM_COL32(120,118,115,255), kPatternPetals },
    { "Neon",     IM_COL32(0,229,255,255),   IM_COL32(6,9,18,252),      IM_COL32(12,19,34,230),    IM_COL32(225,250,255,255), IM_COL32(105,145,165,255), kPatternGrid },
    { "Terminal", IM_COL32(64,230,110,255),  IM_COL32(3,10,5,252),      IM_COL32(7,22,11,230),     IM_COL32(200,255,212,255), IM_COL32(90,150,105,255),  kPatternLines },
    { "Sunset",   IM_COL32(255,132,96,255),  IM_COL32(34,14,34,255),    IM_COL32(48,22,42,215),    IM_COL32(255,240,232,255), IM_COL32(205,160,160,255), kPatternGradient },
    { "Neon Flow", IM_COL32(255,60,200,255), IM_COL32(8,6,18,252), IM_COL32(14,10,28,205),    IM_COL32(248,244,255,255), IM_COL32(165,155,200,255), kPatternFlow },
    { "Winter",   IM_COL32(150,205,255,255), IM_COL32(12,22,42,252),    IM_COL32(22,36,64,255),    IM_COL32(236,246,255,255), IM_COL32(140,165,200,255), kPatternSnow },
    { "Mint",     IM_COL32(92,214,180,255),  IM_COL32(14,28,29,252),    IM_COL32(22,42,42,255),    IM_COL32(232,250,245,255), IM_COL32(128,170,162,255), kPatternBubbles },
};
static const int kDesignCount = (int)(sizeof(kDesigns) / sizeof(kDesigns[0]));

static int g_design = 0;

static bool g_russian = true;
static const char *L(const char *en, const char *ru) { return g_russian ? ru : en; }

// 0 = меню свёрнуто, 1 = открыто полностью.
static float g_anim = 1.0f;
static bool g_firstFrameLogged = false;
static bool g_effects = true;
static std::atomic<bool> g_closing(false);
static ImVec2 g_menuMin(0, 0), g_menuMax(0, 0);
// Пока открыта палитра или тянут ползунок, список не прокручивается.
static bool g_blockScroll = false;
// Цвета, выбранные вручную (Neon Flow их больше не меняет).
static bool g_ownWh = false, g_ownSkeleton = false, g_ownFov = false;
static ImTextureID g_bgTexture = 0;
static ImVec2 g_bgSize(0.0f, 0.0f);

static ImVec4 Col(ImU32 c, float alpha = -1.0f) {
    ImVec4 v = ImGui::ColorConvertU32ToFloat4(c);
    if (alpha >= 0.0f) v.w = alpha;
    return v;
}

static void ApplyDesign(int index) {
    if (index < 0 || index >= kDesignCount) index = 0;
    g_design = index;
    const Design &d = kDesigns[index];

    ImGuiStyle &s = ImGui::GetStyle();

    // Квадратный минималистичный стиль.
    s.WindowRounding = s.ChildRounding = s.FrameRounding = 2.0f;
    s.PopupRounding = s.GrabRounding = s.ScrollbarRounding = 2.0f;
    s.WindowBorderSize = s.ChildBorderSize = s.PopupBorderSize = 1.0f;
    s.FrameBorderSize = 1.0f;
    s.WindowPadding = ImVec2(14.0f, 14.0f);
    s.FramePadding = ImVec2(10.0f, 8.0f);
    s.ItemSpacing = ImVec2(8.0f, 9.0f);
    s.ItemInnerSpacing = ImVec2(9.0f, 6.0f);
    s.ScrollbarSize = 3.0f;
    s.GrabMinSize = 16.0f;

    ImVec4 *c = s.Colors;
    c[ImGuiCol_Text] = Col(d.text);
    c[ImGuiCol_TextDisabled] = Col(d.muted);
    c[ImGuiCol_WindowBg] = Col(d.bg);
    c[ImGuiCol_PopupBg] = Col(d.bg);
    c[ImGuiCol_ChildBg] = Col(d.card);
    c[ImGuiCol_ChildBg].w *= 0.82f; // чтобы эффекты просвечивали
    c[ImGuiCol_Border] = Col(d.accent, 0.35f);
    c[ImGuiCol_Separator] = Col(d.accent, 0.25f);
    c[ImGuiCol_CheckMark] = Col(d.accent);
    c[ImGuiCol_CheckboxSelectedBg] = Col(d.accent, 0.20f);
    c[ImGuiCol_SliderGrab] = Col(d.accent, 0.85f);
    c[ImGuiCol_SliderGrabActive] = Col(d.accent);
    c[ImGuiCol_Button] = c[ImGuiCol_FrameBg] = Col(d.accent, 0.10f);
    c[ImGuiCol_ButtonHovered] = c[ImGuiCol_FrameBgHovered] = Col(d.accent, 0.20f);
    c[ImGuiCol_ButtonActive] = c[ImGuiCol_FrameBgActive] = Col(d.accent, 0.38f);
    c[ImGuiCol_ScrollbarBg] = ImVec4(0, 0, 0, 0);
    c[ImGuiCol_ScrollbarGrab] = Col(d.accent, 0.45f);
    c[ImGuiCol_ModalWindowDimBg] = ImVec4(0, 0, 0, 0.60f);

    // Цвета функций тоже подстраиваются под дизайн.
    wallhackColor = skeletonColor = fovColor = Col(d.accent);
    g_ownWh = g_ownSkeleton = g_ownFov = false;
}

// Переливающийся цвет: offset сдвигает оттенок по кругу.
static ImVec4 Flow(float offset, float alpha = 1.0f) {
    float hue = fmodf((float)ImGui::GetTime() * 0.12f + offset, 1.0f);
    float r, g, b;
    ImGui::ColorConvertHSVtoRGB(hue, 0.75f, 1.0f, r, g, b);
    return ImVec4(r, g, b, alpha);
}

// Вызывается каждый кадр: плавно меняет цвета в дизайне Neon Flow.
static void AnimateDesign() {
    if (kDesigns[g_design].pattern != kPatternFlow) return;

    ImVec4 *c = ImGui::GetStyle().Colors;
    c[ImGuiCol_Border] = Flow(0.0f, 0.55f);
    c[ImGuiCol_Separator] = Flow(0.0f, 0.40f);
    c[ImGuiCol_CheckMark] = c[ImGuiCol_SliderGrabActive] = Flow(0.0f);
    c[ImGuiCol_CheckboxSelectedBg] = Flow(0.0f, 0.25f);
    c[ImGuiCol_SliderGrab] = Flow(0.0f, 0.90f);
    c[ImGuiCol_Button] = c[ImGuiCol_FrameBg] = Flow(0.08f, 0.14f);
    c[ImGuiCol_ButtonHovered] = c[ImGuiCol_FrameBgHovered] = Flow(0.08f, 0.26f);
    c[ImGuiCol_ButtonActive] = c[ImGuiCol_FrameBgActive] = Flow(0.08f, 0.45f);
    c[ImGuiCol_ScrollbarGrab] = Flow(0.0f, 0.55f);

    if (!g_ownWh) wallhackColor = Flow(0.0f);
    if (!g_ownSkeleton) skeletonColor = Flow(0.0f);
    if (!g_ownFov) fovColor = Flow(0.0f);
}

// Мягкие цветные пятна и бегущая неоновая рамка.
static void DrawFlow(ImDrawList *draw, ImVec2 a, ImVec2 b) {
    float t = (float)ImGui::GetTime();
    float w = b.x - a.x, h = b.y - a.y;

    for (int i = 0; i < 3 && g_anim >= 1.0f; i++) {
        ImVec2 center(
            a.x + w * (0.5f + 0.38f * sinf(t * 0.45f + i * 2.1f)),
            a.y + h * (0.5f + 0.40f * cosf(t * 0.33f + i * 1.7f)));
        for (int ring = 10; ring >= 1; ring--) {
            draw->AddCircleFilled(center, w * 0.055f * ring,
                ImGui::GetColorU32(Flow(i / 3.0f, 0.022f)), 48);
        }
    }

    // Периметр из коротких отрезков, у каждого свой оттенок.
    const int parts = 96;
    float total = 2.0f * (w + h);
    auto point = [&](float d) {
        if (d < w) return ImVec2(a.x + d, a.y);
        d -= w;
        if (d < h) return ImVec2(b.x, a.y + d);
        d -= h;
        if (d < w) return ImVec2(b.x - d, b.y);
        return ImVec2(a.x, b.y - (d - w));
    };
    for (int i = 0; i < parts; i++) {
        ImVec2 p0 = point(total * i / parts);
        ImVec2 p1 = point(total * (i + 1) / parts);
        float offset = (float)i / parts;
        draw->AddLine(p0, p1, ImGui::GetColorU32(Flow(offset, 0.22f)), 9.0f);
        draw->AddLine(p0, p1, ImGui::GetColorU32(Flow(offset)), 2.5f);
    }
}

// Картинка заполняет всю область без растяжения (лишнее обрезается).
static void DrawImageCover(ImDrawList *draw, ImVec2 a, ImVec2 b, float rounding) {
    float w = b.x - a.x, h = b.y - a.y;
    if (!g_bgTexture || w <= 0 || h <= 0 || g_bgSize.x <= 0 || g_bgSize.y <= 0) return;

    float image = g_bgSize.x / g_bgSize.y;
    float area = w / h;
    ImVec2 uv0(0, 0), uv1(1, 1);

    if (image > area) {
        float cut = (1.0f - area / image) * 0.5f;
        uv0.x = cut;
        uv1.x = 1.0f - cut;
    } else {
        float cut = (1.0f - image / area) * 0.5f;
        uv0.y = cut;
        uv1.y = 1.0f - cut;
    }

    draw->AddImageRounded(g_bgTexture, a, b, uv0, uv1, IM_COL32_WHITE, rounding);
}

static float Random(int n) {
    float v = sinf(n * 12.9898f) * 43758.5453f;
    return v - floorf(v);
}

// Мерцающие звёзды и редкая падающая звезда.
static void DrawStars(ImDrawList *draw, ImVec2 a, ImVec2 b) {
    float t = (float)ImGui::GetTime();
    float w = b.x - a.x, h = b.y - a.y;

    for (int i = 0; i < 80; i++) {
        float x = a.x + 4.0f + Random(i * 3 + 1) * (w - 8.0f);
        float y = a.y + 4.0f + fmodf(Random(i * 3 + 2) * h + t * (2.0f + Random(i) * 5.0f), h - 8.0f);
        float blink = 0.5f + 0.5f * sinf(t * (1.0f + Random(i * 3 + 3) * 3.0f) + i);
        float radius = 0.6f + Random(i + 90) * 1.2f;
        draw->AddCircleFilled(ImVec2(x, y), radius, IM_COL32(255, 255, 255, (int)(40 + 180 * blink)), 8);
    }

    float cycle = fmodf(t, 4.0f);
    if (cycle < 0.7f) {
        int n = (int)(t / 4.0f);
        float k = cycle / 0.7f;
        ImVec2 head(a.x + w * (0.1f + 0.5f * Random(n + 7)) + k * w * 0.35f,
                    a.y + h * (0.05f + 0.4f * Random(n + 13)) + k * h * 0.18f);
        for (int i = 0; i < 10; i++) {
            float back = i * 4.0f;
            draw->AddLine(ImVec2(head.x - back, head.y - back * 0.5f),
                          ImVec2(head.x - back - 4.0f, head.y - back * 0.5f - 2.0f),
                          IM_COL32(255, 255, 255, (int)((1.0f - i / 10.0f) * 220 * (1.0f - k))), 1.6f);
        }
    }
}

// ---------------- эффект касания ----------------

struct Ripple { ImVec2 pos; float start; };
static Ripple g_ripples[8];
static int g_nextRipple = 0;

static void DrawRipples() {
    float now = (float)ImGui::GetTime();

    if (ImGui::IsMouseClicked(0)) {
        g_ripples[g_nextRipple] = { ImGui::GetIO().MousePos, now };
        g_nextRipple = (g_nextRipple + 1) % 8;
    }

    ImDrawList *draw = ImGui::GetForegroundDrawList();
    ImVec4 accent = ImGui::GetStyle().Colors[ImGuiCol_CheckMark];

    for (const Ripple &r : g_ripples) {
        float k = (now - r.start) / 0.5f;
        if (r.start <= 0.0f || k < 0.0f || k >= 1.0f) continue;

        float fade = 1.0f - k;
        float ease = 1.0f - fade * fade * fade;
        ImVec4 c = accent;

        c.w = 0.28f * fade;
        draw->AddCircleFilled(r.pos, 8.0f + 30.0f * ease, ImGui::GetColorU32(c), 48);
        c.w = 0.95f * fade;
        draw->AddCircle(r.pos, 8.0f + 38.0f * ease, ImGui::GetColorU32(c), 48, 2.0f);

        for (int i = 0; i < 6; i++) {
            float angle = i * 1.0472f + r.start;
            float dist = 14.0f + 36.0f * ease;
            draw->AddCircleFilled(
                ImVec2(r.pos.x + cosf(angle) * dist, r.pos.y + sinf(angle) * dist),
                2.5f * fade, ImGui::GetColorU32(c), 8);
        }
    }
}

// ---------------- эффект открытия как на Mac (genie) ----------------

static float Smooth(float v) {
    v = fminf(1.0f, fmaxf(0.0f, v));
    return v * v * (3.0f - 2.0f * v);
}

struct GenieParams {
    float cx, top, bottom, target, s1, s2, alpha;
};

static ImDrawVert Warp(ImDrawVert v, const GenieParams &g) {
    float height = fmaxf(1.0f, g.bottom - g.top);
    // Сначала низ тянется к "доку", потом туда же уезжает верх.
    float top = g.top + (g.target - g.top) * g.s2;
    float bottom = g.bottom + (g.target - g.bottom) * g.s1;
    float y = top + (v.pos.y - g.top) / height * (bottom - top);
    // Чем ближе к доку, тем уже: получается изогнутая воронка.
    float funnel = g.s1 * Smooth((y - g.top) / fmaxf(1.0f, g.target - g.top));
    float narrow = g.cx + (v.pos.x - g.cx) * 0.10f;
    v.pos.x = v.pos.x + (narrow - v.pos.x) * funnel;
    v.pos.y = y;

    unsigned a = (unsigned)(((v.col >> IM_COL32_A_SHIFT) & 0xFF) * g.alpha);
    v.col = (v.col & ~IM_COL32_A_MASK) | (a << IM_COL32_A_SHIFT);
    return v;
}

static ImDrawVert Middle(const ImDrawVert &a, const ImDrawVert &b) {
    ImDrawVert m;
    m.pos = ImVec2((a.pos.x + b.pos.x) * 0.5f, (a.pos.y + b.pos.y) * 0.5f);
    m.uv = ImVec2((a.uv.x + b.uv.x) * 0.5f, (a.uv.y + b.uv.y) * 0.5f);
    m.col = 0;
    for (int shift = 0; shift < 32; shift += 8) {
        m.col |= ((((a.col >> shift) & 0xFF) + ((b.col >> shift) & 0xFF)) / 2) << shift;
    }
    return m;
}

struct GenieBuilder {
    ImVector<ImDrawVert> vtx;
    ImVector<ImDrawIdx> idx;
    ImVector<ImDrawCmd> cmds;
    ImDrawCmd cmd;

    void Begin(const ImDrawCmd &source) {
        cmd = source;
        cmd.VtxOffset = vtx.Size;
        cmd.IdxOffset = idx.Size;
    }
    void End() {
        cmd.ElemCount = idx.Size - cmd.IdxOffset;
        if (cmd.ElemCount > 0) cmds.push_back(cmd);
    }
    // Большие треугольники дробятся, иначе изгиб был бы угловатым.
    void Triangle(const ImDrawVert &a, const ImDrawVert &b, const ImDrawVert &c,
                  const GenieParams &g, int depth) {
        auto length = [](const ImDrawVert &p, const ImDrawVert &q) {
            float dx = p.pos.x - q.pos.x, dy = p.pos.y - q.pos.y;
            return dx * dx + dy * dy;
        };
        float ab = length(a, b), bc = length(b, c), ca = length(c, a);
        float longest = fmaxf(ab, fmaxf(bc, ca));

        if (depth < 12 && longest > 32.0f * 32.0f) {
            if (longest == ab) {
                ImDrawVert m = Middle(a, b);
                Triangle(a, m, c, g, depth + 1);
                Triangle(m, b, c, g, depth + 1);
            } else if (longest == bc) {
                ImDrawVert m = Middle(b, c);
                Triangle(a, b, m, g, depth + 1);
                Triangle(a, m, c, g, depth + 1);
            } else {
                ImDrawVert m = Middle(c, a);
                Triangle(a, b, m, g, depth + 1);
                Triangle(m, b, c, g, depth + 1);
            }
            return;
        }

        if (vtx.Size - (int)cmd.VtxOffset > 65000) {
            End();
            Begin(cmd);
        }
        const ImDrawVert *corners[3] = { &a, &b, &c };
        for (int i = 0; i < 3; i++) {
            idx.push_back((ImDrawIdx)(vtx.Size - cmd.VtxOffset));
            vtx.push_back(Warp(*corners[i], g));
        }
    }
};

static void ApplyGenie(ImDrawData *data, ImVec2 screen) {
    if (g_anim >= 1.0f) return;

    float closed = 1.0f - g_anim;
    GenieParams g;
    g.cx = screen.x * 0.5f;
    g.top = g_menuMin.y;
    g.bottom = g_menuMax.y;
    g.target = screen.y - 8.0f;
    g.s1 = Smooth(closed / 0.5f);
    g.s2 = Smooth((closed - 0.28f) / 0.72f);
    g.alpha = Smooth(g_anim / 0.22f);

    ImDrawList *fovList = ImGui::GetBackgroundDrawList(); // круг FOV не трогаем

    data->TotalVtxCount = 0;
    data->TotalIdxCount = 0;

    for (ImDrawList *list : data->CmdLists) {
        if (list != fovList) {
            GenieBuilder out;
            for (const ImDrawCmd &source : list->CmdBuffer) {
                if (source.UserCallback) continue;
                ImDrawCmd open = source;
                open.ClipRect = ImVec4(0, 0, screen.x, screen.y);
                out.Begin(open);
                for (unsigned i = 0; i + 2 < source.ElemCount; i += 3) {
                    ImDrawVert v[3];
                    for (int k = 0; k < 3; k++) {
                        v[k] = list->VtxBuffer[source.VtxOffset + list->IdxBuffer[source.IdxOffset + i + k]];
                    }
                    out.Triangle(v[0], v[1], v[2], g, 0);
                }
                out.End();
            }
            list->VtxBuffer.swap(out.vtx);
            list->IdxBuffer.swap(out.idx);
            list->CmdBuffer.swap(out.cmds);
        }
        data->TotalVtxCount += list->VtxBuffer.Size;
        data->TotalIdxCount += list->IdxBuffer.Size;
    }
}

// Блики на перламутре и пробегающий луч света.
static void DrawShine(ImDrawList *draw, ImVec2 a, ImVec2 b, float t) {
    float w = b.x - a.x, h = b.y - a.y;

    float x = a.x + fmodf(t * 0.22f, 1.8f) * w - w * 0.4f;
    if (g_anim >= 1.0f) {
        for (int i = -14; i <= 14; i++) {
            int alpha = (int)(26.0f * (1.0f - fabsf((float)i) / 15.0f));
            draw->AddLine(ImVec2(x + i * 3.0f + w * 0.3f, a.y), ImVec2(x + i * 3.0f - w * 0.1f, b.y),
                          IM_COL32(230, 200, 255, alpha), 3.0f);
        }
    }

    for (int i = 0; i < 18; i++) {
        float phase = t * (0.35f + Random(i) * 0.4f) + Random(i + 40);
        int n = i + (int)phase * 31;
        float k = sinf((phase - floorf(phase)) * 3.14159f);
        ImVec2 p(a.x + 10 + Random(n) * (w - 20), a.y + 10 + Random(n + 5) * (h - 20));
        float size = 7.0f * k * k;
        ImU32 color = IM_COL32(255, 235, 255, (int)(230 * k));
        draw->AddLine(ImVec2(p.x - size, p.y), ImVec2(p.x + size, p.y), color, 1.2f);
        draw->AddLine(ImVec2(p.x, p.y - size), ImVec2(p.x, p.y + size), color, 1.2f);
        draw->AddCircleFilled(p, 1.6f * k, color, 8);
    }
}

// Импульсы бегут по линиям сетки, сверху вниз идёт сканер.
static void DrawPulses(ImDrawList *draw, ImVec2 a, ImVec2 b, float t) {
    float w = b.x - a.x, h = b.y - a.y;

    for (int i = 0; i < 14; i++) {
        bool vertical = i % 2 == 0;
        float span = vertical ? h : w;
        float across = (float)(int)(1 + Random(i) * ((vertical ? w : h) / 24.0f - 1)) * 24.0f;
        float head = fmodf(t * (60.0f + Random(i + 3) * 90.0f) + Random(i + 9) * span, span - 40.0f);
        for (int k = 0; k < 8; k++) {
            float d = head + k * 5.0f;
            ImVec2 p0 = vertical ? ImVec2(a.x + across, a.y + d) : ImVec2(a.x + d, a.y + across);
            ImVec2 p1 = vertical ? ImVec2(p0.x, p0.y + 5) : ImVec2(p0.x + 5, p0.y);
            draw->AddLine(p0, p1, IM_COL32(0, 229, 255, 25 + k * 28), 2.0f);
        }
    }

    float y = a.y + 20 + fmodf(t * 110.0f, h - 24.0f);
    for (int k = 0; k < 16; k++) {
        draw->AddLine(ImVec2(a.x, y - k), ImVec2(b.x, y - k), IM_COL32(0, 229, 255, 60 - k * 4 < 0 ? 0 : 60 - k * 4));
    }
}

// «Матричный дождь».
static void DrawMatrix(ImDrawList *draw, ImVec2 a, ImVec2 b, float t) {
    float w = b.x - a.x, h = b.y - a.y;
    int columns = (int)(w / 14.0f);

    for (int i = 0; i < columns; i++) {
        float head = fmodf(t * (45.0f + Random(i) * 80.0f) + Random(i + 17) * h, h + 160.0f);
        for (int k = 0; k < 11; k++) {
            float y = head - k * 14.0f;
            if (y < 0 || y > h - 16) continue;
            int code = 33 + (int)(Random(i * 97 + (int)((head - y) / 14) + (int)(t * 6 + i + k) * 13) * 90);
            char glyph[2] = { (char)code, 0 };
            ImU32 color = k == 0 ? IM_COL32(220, 255, 225, 230) : IM_COL32(64, 230, 110, 170 - k * 15);
            draw->AddText(ImVec2(a.x + 4 + i * 14.0f, a.y + y), color, glyph);
        }
    }
}

// Солнце и три волны.
static void DrawSunset(ImDrawList *draw, ImVec2 a, ImVec2 b, float t) {
    float w = b.x - a.x, h = b.y - a.y;
    ImVec2 sun(a.x + w * 0.5f, a.y + h * 0.66f + sinf(t * 0.5f) * 6.0f);
    float radius = w * 0.2f;

    for (int i = 5; i >= 1; i--) {
        draw->AddCircleFilled(sun, radius + i * 9.0f + sinf(t * 2.0f) * 2.0f, IM_COL32(255, 150, 90, 14), 64);
    }
    draw->AddCircleFilled(sun, radius, IM_COL32(255, 176, 100, 210), 64);

    const ImU32 colors[3] = {
        IM_COL32(190, 70, 100, 150), IM_COL32(125, 45, 90, 185), IM_COL32(70, 25, 66, 225)
    };
    for (int layer = 0; layer < 3; layer++) {
        float base = a.y + h * (0.72f + layer * 0.08f);
        const int parts = 40;
        for (int i = 0; i < parts; i++) {
            float x0 = a.x + w * i / parts, x1 = a.x + w * (i + 1) / parts;
            float speed = t * (1.0f + layer * 0.45f);
            float y0 = base + sinf(i * 0.32f + speed + layer * 2) * 9.0f;
            float y1 = base + sinf((i + 1) * 0.32f + speed + layer * 2) * 9.0f;
            draw->AddQuadFilled(ImVec2(x0, y0), ImVec2(x1, y1), ImVec2(x1, b.y), ImVec2(x0, b.y), colors[layer]);
        }
    }
}

// Частицы: лепестки, пузырьки или снег.
static void DrawParticles(ImDrawList *draw, ImVec2 a, ImVec2 b, float t, int kind) {
    float w = b.x - a.x, h = b.y - a.y;
    int count = kind == kPatternSnow ? 70 : 30;

    for (int i = 0; i < count; i++) {
        float speed = 12.0f + Random(i + 2) * 32.0f;
        float path = fmodf(Random(i + 1) * h + t * speed, h - 24.0f);
        float x = a.x + 12 + Random(i) * (w - 24) + sinf(t * (0.6f + Random(i + 4)) + i) * 8.0f;
        float y = kind == kPatternBubbles ? b.y - 12 - path : a.y + 12 + path;
        float size = 1.0f + Random(i + 3) * 2.5f;

        if (kind == kPatternSnow) {
            draw->AddCircleFilled(ImVec2(x, y), size, IM_COL32(255, 255, 255, 190), 10);
        } else if (kind == kPatternBubbles) {
            draw->AddCircle(ImVec2(x, y), size * 3.0f, IM_COL32(120, 240, 205, 120), 20, 1.2f);
            draw->AddCircleFilled(ImVec2(x - size, y - size), size * 0.6f, IM_COL32(230, 255, 248, 150), 8);
        } else {
            float angle = t * (0.8f + Random(i + 5)) + i;
            float cs = cosf(angle) * size * 2.4f, sn = sinf(angle) * size * 2.4f;
            draw->AddQuadFilled(ImVec2(x + cs, y + sn), ImVec2(x - sn * 0.5f, y + cs * 0.5f),
                                ImVec2(x - cs, y - sn), ImVec2(x + sn * 0.5f, y - cs * 0.5f),
                                IM_COL32(236, 130, 160, 130));
        }
    }
}

static void DrawBackground() {
    const Design &d = kDesigns[g_design];
    ImDrawList *draw = ImGui::GetWindowDrawList();
    ImVec2 a = ImGui::GetWindowPos();
    ImVec2 size = ImGui::GetWindowSize();
    ImVec2 b(a.x + size.x, a.y + size.y);

    if (d.pattern == kPatternImage) {
        DrawImageCover(draw, a, b, 2.0f);
        draw->AddRectFilled(a, b, IM_COL32(14, 6, 28, 115), 2.0f);
    } else if (d.pattern == kPatternGradient) {
        ImU32 top = IM_COL32(118, 44, 66, 255);
        draw->AddRectFilledMultiColor(a, b, top, top, d.bg, d.bg);
    } else if (d.pattern == kPatternGrid) {
        ImU32 line = IM_COL32(0, 229, 255, 22);
        for (float x = a.x + 24; x < b.x; x += 24) draw->AddLine(ImVec2(x, a.y), ImVec2(x, b.y), line);
        for (float y = a.y + 24; y < b.y; y += 24) draw->AddLine(ImVec2(a.x, y), ImVec2(b.x, y), line);
    } else if (d.pattern == kPatternLines) {
        for (float y = a.y + 4; y < b.y; y += 5) draw->AddLine(ImVec2(a.x, y), ImVec2(b.x, y), IM_COL32(64, 230, 110, 14));
    }
    if (g_effects) {
        float t = (float)ImGui::GetTime();
        switch (d.pattern) {
            case kPatternImage:    DrawShine(draw, a, b, t); break;
            case kPatternStars:    DrawStars(draw, a, b); break;
            case kPatternGrid:     DrawPulses(draw, a, b, t); break;
            case kPatternLines:    DrawMatrix(draw, a, b, t); break;
            case kPatternGradient: DrawSunset(draw, a, b, t); break;
            case kPatternPetals:
            case kPatternBubbles:
            case kPatternSnow:     DrawParticles(draw, a, b, t, d.pattern); break;
            default: break;
        }
    }
    if (d.pattern == kPatternFlow) {
        DrawFlow(draw, a, b);
    } else {
        draw->AddRect(a, b, ImGui::GetColorU32(ImGuiCol_Border), 2.0f);
    }
}

// =====================================================
// UI
// =====================================================

// Стеклянный блик сверху и тень снизу.
static void EndCard() {
    ImDrawList *draw = ImGui::GetWindowDrawList();
    ImVec2 a = ImGui::GetWindowPos();
    ImVec2 size = ImGui::GetWindowSize();
    ImVec2 b(a.x + size.x, a.y + size.y);
    ImU32 light = IM_COL32(255, 255, 255, 24), clear = IM_COL32(255, 255, 255, 0);
    draw->AddRectFilledMultiColor(ImVec2(a.x + 1, a.y + 1), ImVec2(b.x - 1, a.y + size.y * 0.45f),
                                  light, light, clear, clear);
    draw->AddLine(ImVec2(a.x + 2, b.y - 2), ImVec2(b.x - 2, b.y - 2), IM_COL32(0, 0, 0, 70), 2.0f);
    ImGui::EndChild();
}

static void BeginCard(const char *id) {
    ImGui::BeginChild(id, ImVec2(0, 0), ImGuiChildFlags_Borders | ImGuiChildFlags_AutoResizeY);
}

// Квадратик цвета и своя неподвижная палитра без прокрутки.
static void ColorSquare(const char *name, ImVec4 *color) {
    float side = ImGui::GetFrameHeight();
    ImGui::PushID(name);
    if (ImGui::ColorButton("##square", *color,
            ImGuiColorEditFlags_NoTooltip | ImGuiColorEditFlags_NoDragDrop, ImVec2(side, side))) {
        ImGui::OpenPopup("PICKER");
    }

    ImVec2 screen = ImGui::GetIO().DisplaySize;
    ImGui::SetNextWindowPos(ImVec2(screen.x * 0.5f, screen.y * 0.5f), ImGuiCond_Always, ImVec2(0.5f, 0.5f));

    if (ImGui::BeginPopup("PICKER",
            ImGuiWindowFlags_NoMove | ImGuiWindowFlags_AlwaysAutoResize |
            ImGuiWindowFlags_NoScrollbar | ImGuiWindowFlags_NoScrollWithMouse)) {
        g_blockScroll = true;
        ImGui::TextUnformatted(name);
        ImGui::SetNextItemWidth(fminf(230.0f, screen.y - 140.0f));
        if (ImGui::ColorPicker4("##picker", (float *)color,
                ImGuiColorEditFlags_NoInputs | ImGuiColorEditFlags_NoLabel |
                ImGuiColorEditFlags_NoSidePreview | ImGuiColorEditFlags_NoSmallPreview |
                ImGuiColorEditFlags_NoDragDrop)) {
            if (color == &wallhackColor) g_ownWh = true;
            if (color == &skeletonColor) g_ownSkeleton = true;
            if (color == &fovColor) g_ownFov = true;
        }
        if (ImGui::Button(L("DONE", "ГОТОВО"), ImVec2(-1.0f, 36.0f))) ImGui::CloseCurrentPopup();
        ImGui::EndPopup();
    }
    ImGui::PopID();
}

// Галочка слева, квадратик цвета справа.
static void Feature(const char *name, bool *enabled, ImVec4 *color) {
    BeginCard(name);
    float right = ImGui::GetCursorPosX() + ImGui::GetContentRegionAvail().x;
    ImGui::Checkbox(name, enabled);
    if (color) {
        ImGui::SameLine(right - ImGui::GetFrameHeight());
        ColorSquare(name, color);
    }
    EndCard();
}

static void RadiusSlider(const char *label, const char *id, float *value) {
    ImGui::TextDisabled("%s", label);
    ImGui::SetNextItemWidth(-1.0f);
    ImGui::SliderFloat(id, value, 5.0f, 150.0f, "%.0f px");
    if (ImGui::IsItemActive()) g_blockScroll = true;
}

// Миниатюра меню в стиле конкретного дизайна.
static void DrawPreview(ImDrawList *draw, ImVec2 a, ImVec2 b, const Design &d) {
    float w = b.x - a.x, h = b.y - a.y;
    draw->PushClipRect(a, b, true);
    draw->AddRectFilled(a, b, d.bg | IM_COL32_A_MASK, 6.0f);

    if (d.pattern == kPatternImage) {
        DrawImageCover(draw, a, b, 6.0f);
    } else if (d.pattern == kPatternGradient) {
        ImU32 top = IM_COL32(150, 60, 80, 255);
        draw->AddRectFilledMultiColor(a, b, top, top, d.bg, d.bg);
        draw->AddCircleFilled(ImVec2(a.x + w * 0.5f, a.y + h * 0.62f), w * 0.22f, IM_COL32(255, 176, 100, 230), 32);
        draw->AddRectFilled(ImVec2(a.x, a.y + h * 0.66f), b, IM_COL32(95, 35, 78, 235));
    } else if (d.pattern == kPatternGrid) {
        for (float x = a.x + 12; x < b.x; x += 12) draw->AddLine(ImVec2(x, a.y), ImVec2(x, b.y), IM_COL32(0, 229, 255, 40));
        for (float y = a.y + 12; y < b.y; y += 12) draw->AddLine(ImVec2(a.x, y), ImVec2(b.x, y), IM_COL32(0, 229, 255, 40));
    } else if (d.pattern == kPatternLines) {
        for (int i = 0; i < 30; i++) {
            ImVec2 p(a.x + 3 + (i % 8) * (w - 6) / 8, a.y + Random(i) * h);
            draw->AddLine(p, ImVec2(p.x, p.y + 9), IM_COL32(64, 230, 110, 60 + (int)(Random(i + 3) * 150)), 2.0f);
        }
    } else if (d.pattern == kPatternFlow) {
        for (int i = 0; i < 3; i++) {
            ImVec2 c(a.x + w * (0.2f + 0.3f * i), a.y + h * (0.3f + 0.25f * i));
            for (int r = 5; r >= 1; r--) draw->AddCircleFilled(c, w * 0.08f * r, ImGui::GetColorU32(Flow(i / 3.0f, 0.07f)), 24);
        }
    } else if (d.pattern != kPatternNone) {
        for (int i = 0; i < 22; i++) {
            ImVec2 p(a.x + Random(i) * w, a.y + Random(i + 30) * h);
            if (d.pattern == kPatternPetals) draw->AddCircleFilled(p, 2.5f, IM_COL32(236, 130, 160, 170), 8);
            else if (d.pattern == kPatternBubbles) draw->AddCircle(p, 2.0f + Random(i + 5) * 4.0f, IM_COL32(120, 240, 205, 160), 14);
            else draw->AddCircleFilled(p, 0.6f + Random(i + 5) * 1.3f, IM_COL32(255, 255, 255, 220), 8);
        }
    }

    // Мини-интерфейс: шапка и две карточки с галочками.
    ImU32 accent = d.pattern == kPatternFlow ? ImGui::GetColorU32(Flow(0.0f)) : d.accent;
    for (int row = 0; row < 3; row++) {
        float y = a.y + 6 + row * (h - 28) / 3.0f;
        ImVec2 r0(a.x + 6, y), r1(b.x - 6, y + (h - 28) / 3.0f - 4);
        float mid = (r0.y + r1.y) * 0.5f;
        draw->AddRectFilled(r0, r1, d.card, 2.0f);
        draw->AddRect(r0, r1, (accent & ~IM_COL32_A_MASK) | IM_COL32(0, 0, 0, 90), 2.0f);
        if (row > 0) draw->AddRectFilled(ImVec2(r0.x + 4, mid - 3), ImVec2(r0.x + 10, mid + 3), accent, 1.0f);
        draw->AddLine(ImVec2(r0.x + (row ? 15 : 5), mid), ImVec2(r0.x + w * (row ? 0.55f : 0.35f), mid), d.text, 2.0f);
    }
    draw->PopClipRect();
}

static void DesignWindow(float screenW, float screenH) {
    // В горизонтальном экране 5 колонок, в вертикальном 3: всё влезает без прокрутки.
    int columns = screenW > screenH ? 5 : 3;
    int rows = (kDesignCount + columns - 1) / columns;
    float gap = 8.0f;
    float tileW = fminf(100.0f, (screenW - 44.0f - gap * (columns - 1)) / columns);
    float tileH = fminf(128.0f, (screenH - 170.0f - gap * (rows - 1)) / rows);
    float width = tileW * columns + gap * (columns - 1) + 28.0f;

    ImGui::SetNextWindowPos(ImVec2(screenW * 0.5f, screenH * 0.5f), ImGuiCond_Always, ImVec2(0.5f, 0.5f));
    ImGui::SetNextWindowSizeConstraints(ImVec2(width, 0), ImVec2(width, screenH));

    if (!ImGui::BeginPopupModal("DESIGN_WINDOW", nullptr,
            ImGuiWindowFlags_NoTitleBar | ImGuiWindowFlags_NoMove |
            ImGuiWindowFlags_NoScrollbar | ImGuiWindowFlags_NoScrollWithMouse |
            ImGuiWindowFlags_AlwaysAutoResize | ImGuiWindowFlags_NoSavedSettings)) {
        return;
    }

    g_blockScroll = true;
    ImGui::TextUnformatted(L("CHOOSE DESIGN", "ВЫБЕРИ ДИЗАЙН"));

    for (int i = 0; i < kDesignCount; i++) {
        if (i % columns != 0) ImGui::SameLine(0.0f, gap);
        ImGui::PushID(i);
        if (ImGui::InvisibleButton("tile", ImVec2(tileW, tileH))) ApplyDesign(i);
        ImGui::PopID();

        ImDrawList *draw = ImGui::GetWindowDrawList();
        ImVec2 a = ImGui::GetItemRectMin(), b = ImGui::GetItemRectMax();
        ImVec2 preview(b.x, b.y - 20.0f);
        bool selected = (g_design == i);

        draw->AddRectFilled(ImVec2(a.x + 2, a.y + 4), ImVec2(b.x + 2, preview.y + 4), IM_COL32(0, 0, 0, 90), 7.0f);
        DrawPreview(draw, a, preview, kDesigns[i]);
        draw->AddRect(a, preview,
            selected ? ImGui::GetColorU32(ImGuiCol_CheckMark) : IM_COL32(128, 128, 140, 110),
            6.0f, 0, selected ? 2.5f : 1.0f);

        ImVec2 text = ImGui::CalcTextSize(kDesigns[i].name);
        draw->AddText(ImVec2(a.x + (tileW - text.x) * 0.5f, preview.y + 3.0f),
            ImGui::GetColorU32(selected ? ImGuiCol_Text : ImGuiCol_TextDisabled), kDesigns[i].name);

        if (selected) {
            ImVec2 c(b.x - 11.0f, a.y + 11.0f);
            draw->AddCircleFilled(c, 9.0f, ImGui::GetColorU32(ImGuiCol_CheckMark), 24);
            ImVec2 tick[3] = { ImVec2(c.x - 4, c.y), ImVec2(c.x - 1, c.y + 3), ImVec2(c.x + 5, c.y - 3) };
            draw->AddPolyline(tick, 3, kDesigns[i].bg | IM_COL32_A_MASK, 0, 2.0f);
        }
    }

    if (ImGui::Button(L("DONE", "ГОТОВО"), ImVec2(-1.0f, 38.0f))) {
        ImGui::CloseCurrentPopup();
    }
    ImGui::EndPopup();
}

static bool DrawMenuWindow(float screenW, float screenH) {
    bool close = false;
    float winW = fmaxf(260.0f, fminf(360.0f, screenW - 24.0f));
    float winH = fmaxf(300.0f, fminf(520.0f, screenH - 40.0f));

    ImGui::SetNextWindowSize(ImVec2(winW, winH), ImGuiCond_Always);
    ImGui::SetNextWindowPos(ImVec2((screenW - winW) * 0.5f, (screenH - winH) * 0.5f), ImGuiCond_Always);
    ImGui::Begin("NOVA", nullptr,
        ImGuiWindowFlags_NoDecoration | ImGuiWindowFlags_NoMove | ImGuiWindowFlags_NoSavedSettings);

    g_menuMin = ImGui::GetWindowPos();
    g_menuMax = ImVec2(g_menuMin.x + ImGui::GetWindowSize().x, g_menuMin.y + ImGui::GetWindowSize().y);
    DrawBackground();

    BeginCard("HEADER");
    float right = ImGui::GetCursorPosX() + ImGui::GetContentRegionAvail().x;
    ImGui::AlignTextToFramePadding();
    ImGui::TextUnformatted("NOVA");
    float side = ImGui::GetFrameHeight();
    ImGui::SameLine(right - side);
    if (ImGui::Button("X", ImVec2(side, side))) close = true;
    EndCard();

    const char *tabs[] = {
        L("VISUALS###t0", "ВИЗУАЛ###t0"), L("AIM###t1", "АИМ###t1"), L("SETTINGS###t2", "НАСТРОЙКИ###t2") };
    float tabW = (ImGui::GetContentRegionAvail().x - ImGui::GetStyle().ItemSpacing.x * 2.0f) / 3.0f;

    for (int i = 0; i < 3; i++) {
        if (i > 0) ImGui::SameLine();
        bool active = (selectedTab == i);
        ImVec4 tabColor = Col(kDesigns[g_design].card);
        if (active) {
            tabColor = ImGui::GetStyle().Colors[ImGuiCol_CheckMark];
            tabColor.w = 0.42f;
        }
        ImGui::PushStyleColor(ImGuiCol_Button, tabColor);
        if (ImGui::Button(tabs[i], ImVec2(tabW, 36.0f))) selectedTab = i;
        ImGui::PopStyleColor();
    }

    ImGui::PushStyleColor(ImGuiCol_ChildBg, ImVec4(0, 0, 0, 0));
    ImGui::BeginChild("CONTENT", ImVec2(0, 0));
    ImGui::PopStyleColor();

    if (selectedTab == 0) {
        Feature(L("Wallhack (ESP)", "Валлхак (ESP)"), &show_wh, &wallhackColor);
        Feature(L("Skeleton", "Скелет"), &show_skeleton, &skeletonColor);
    } else if (selectedTab == 1) {
        BeginCard("AIMBOT");
        ImGui::Checkbox(L("Aimbot###aim_on", "Аимбот###aim_on"), &show_aimbot);
        if (show_aimbot) RadiusSlider(L("AIM RADIUS", "РАДИУС АИМА"), "##aim", &aim_radius);
        EndCard();

        Feature(L("Silent Aim", "Сайлент аим"), &show_silent, nullptr);
        if (show_silent) {
            Feature(L("Show FOV", "Показать FOV"), &show_fov, &fovColor);
            BeginCard("FOV");
            RadiusSlider(L("FOV RADIUS", "РАДИУС FOV"), "##fov", &fov_radius);
            EndCard();
        }
    } else {
        ImGui::PushStyleColor(ImGuiCol_Button, Col(kDesigns[g_design].card));
        if (ImGui::Button(L("CHOOSE DESIGN###design", "ВЫБРАТЬ ДИЗАЙН###design"), ImVec2(-1.0f, 42.0f))) {
            ImGui::OpenPopup("DESIGN_WINDOW");
        }
        ImGui::PopStyleColor();

        BeginCard("EFFECTS");
        ImGui::Checkbox(L("Effects###fx", "Эффекты###fx"), &g_effects);
        EndCard();

        BeginCard("LANGUAGE");
        ImGui::TextDisabled("%s", L("Language", "Язык"));
        float half = (ImGui::GetContentRegionAvail().x - ImGui::GetStyle().ItemSpacing.x) * 0.5f;
        if (ImGui::RadioButton("Русский", g_russian)) g_russian = true;
        ImGui::SameLine(half);
        if (ImGui::RadioButton("English", !g_russian)) g_russian = false;
        EndCard();

        BeginCard("INFO");
        ImGui::TextDisabled(L("Design: %s", "Дизайн: %s"), kDesigns[g_design].name);
        ImGui::TextDisabled(L("Image: %s", "Картинка: %s"),
            g_bgTexture ? L("READY", "ГОТОВА") : L("NOT LOADED", "НЕ ЗАГРУЖЕНА"));
        EndCard();

        DesignWindow(screenW, screenH);
    }

    ImGui::EndChild();
    ImGui::End();
    return close;
}

// =====================================================
// PEARL BASE64 TEXTURES
// =====================================================

// Purple.txt вшивается прямо в dylib во время компиляции,
// поэтому на устройстве никакие файлы не нужны.
// Файл должен лежать рядом с Makefile (в корне проекта).
#define EMBED_FILE(symbol, file)                \
    __asm__(                                    \
        ".section __TEXT,__const\n"             \
        ".private_extern _" #symbol "\n"        \
        ".globl _" #symbol "\n"                 \
        "_" #symbol ":\n"                       \
        ".incbin \"" file "\"\n"                 \
        ".private_extern _" #symbol "_end\n"    \
        ".globl _" #symbol "_end\n"             \
        "_" #symbol "_end:\n"                   \
        ".text\n"                               \
    );                                          \
    extern "C" const char symbol[];             \
    extern "C" const char symbol##_end[];

EMBED_FILE(nova_purple_b64, "Purple.txt")
EMBED_FILE(nova_font, "font.ttf") // шрифт с русскими буквами

static id<MTLTexture> LoadBase64Texture(
    id<MTLDevice> device,
    NSString *filename,
    const char *start,
    const char *end
) {
    if (!device || !start || end <= start) {
        return nil;
    }

    NSString *base64 = [[NSString alloc]
        initWithBytes:start
        length:(NSUInteger)(end - start)
        encoding:NSUTF8StringEncoding
    ];

    if (!base64) {
        NSLog(@"[NOVA] Embedded text is not UTF-8: %@", filename);
        return nil;
    }

    // Remove spaces and line breaks.
    NSCharacterSet *whitespace =
        [NSCharacterSet whitespaceAndNewlineCharacterSet];

    NSArray *parts =
        [base64 componentsSeparatedByCharactersInSet:whitespace];

    base64 = [parts componentsJoinedByString:@""];

    // Support data URI format.
    if ([base64 hasPrefix:@"data:"]) {
        NSRange comma = [base64 rangeOfString:@","];

        if (comma.location != NSNotFound) {
            base64 = [base64 substringFromIndex:comma.location + 1];
        }
    }

    NSData *imageData = [[NSData alloc]
        initWithBase64EncodedString:base64
        options:NSDataBase64DecodingIgnoreUnknownCharacters
    ];

    if (!imageData || imageData.length == 0) {
        NSLog(
            @"[NOVA] Invalid Base64 data: %@",
            filename
        );
        return nil;
    }

    UIImage *image = [UIImage imageWithData:imageData];

    if (!image || !image.CGImage) {
        NSLog(
            @"[NOVA] Invalid image data: %@",
            filename
        );
        return nil;
    }

    MTKTextureLoader *loader =
        [[MTKTextureLoader alloc] initWithDevice:device];

    NSError *textureError = nil;

    NSDictionary *options = @{
        MTKTextureLoaderOptionSRGB: @NO,
        MTKTextureLoaderOptionTextureUsage:
            @(MTLTextureUsageShaderRead),
        MTKTextureLoaderOptionTextureStorageMode:
            @(MTLStorageModeShared)
    };

    id<MTLTexture> texture = [
        loader newTextureWithCGImage:image.CGImage
        options:options
        error:&textureError
    ];

    if (!texture) {
        NSLog(
            @"[NOVA] Metal texture error %@: %@",
            filename,
            textureError
        );
        return nil;
    }

    NSLog(
        @"[NOVA] Texture loaded: %@ (%lux%lu)",
        filename,
        (unsigned long)texture.width,
        (unsigned long)texture.height
    );

    return texture;
}

static void LoadPearlTextures(id<MTLDevice> device) {
    if (g_texturesAttempted || !device) {
        return;
    }

    g_texturesAttempted = true;

    g_purpleTexture = LoadBase64Texture(
        device,
        @"Purple.txt",
        nova_purple_b64,
        nova_purple_b64_end
    );

    if (g_purpleTexture) {
        g_bgTexture = (ImTextureID)(__bridge void *)g_purpleTexture;
        g_bgSize = ImVec2(
            (float)g_purpleTexture.width,
            (float)g_purpleTexture.height
        );
    }
}

// =====================================================
// OVERLAY VISIBILITY
// =====================================================

static bool ShouldRenderOverlay(void) {
    return isMenuOpen.load() || (show_silent && show_fov);
}

static void UpdateOverlayVisibility(Menu *menu) {
    if (!menu) {
        return;
    }

    UIView *overlayView = menu.view;

    if (!overlayView) {
        return;
    }

    bool shouldShow = ShouldRenderOverlay();

    overlayView.hidden = !shouldShow;

    if ([overlayView isKindOfClass:[MTKView class]]) {
        MTKView *metalView = (MTKView *)overlayView;
        metalView.paused = !shouldShow;
    }
}

// =====================================================
// TOUCH INPUT
// =====================================================

@interface NOVAMTKView : MTKView
@end

@implementation NOVAMTKView

- (BOOL)pointInside:(CGPoint)point
          withEvent:(UIEvent *)event {
    (void)point;
    (void)event;

    return isMenuOpen.load();
}

- (void)touchesBegan:(NSSet<UITouch *> *)touches
           withEvent:(UIEvent *)event {
    [super touchesBegan:touches withEvent:event];

    UITouch *touch = touches.anyObject;

    if (!touch) {
        return;
    }

    CGPoint point = [touch locationInView:self];

    g_touchX.store((float)point.x);
    g_touchY.store((float)point.y);
    g_touchDown.store(true);

    g_previousTouchPoint = point;
    g_touchTracking = true;
    g_pendingWheel.store(0.0f);
}

- (void)touchesMoved:(NSSet<UITouch *> *)touches
           withEvent:(UIEvent *)event {
    [super touchesMoved:touches withEvent:event];

    UITouch *touch = touches.anyObject;

    if (!touch) {
        return;
    }

    CGPoint point = [touch locationInView:self];

    g_touchX.store((float)point.x);
    g_touchY.store((float)point.y);

    if (!g_touchTracking) {
        return;
    }

    float deltaY =
        (float)(point.y - g_previousTouchPoint.y);

    if (fabsf(deltaY) > 0.5f) {
        float oldValue = g_pendingWheel.load();

        while (true) {
            float newValue =
                oldValue + deltaY / 45.0f;

            newValue = fmaxf(
                -4.0f,
                fminf(4.0f, newValue)
            );

            if (g_pendingWheel.compare_exchange_weak(
                oldValue,
                newValue
            )) {
                break;
            }
        }
    }

    g_previousTouchPoint = point;
}

- (void)touchesEnded:(NSSet<UITouch *> *)touches
           withEvent:(UIEvent *)event {
    [super touchesEnded:touches withEvent:event];

    UITouch *touch = touches.anyObject;

    if (touch) {
        CGPoint point = [touch locationInView:self];

        g_touchX.store((float)point.x);
        g_touchY.store((float)point.y);
    }

    g_touchDown.store(false);
    g_touchTracking = false;
}

- (void)touchesCancelled:(NSSet<UITouch *> *)touches
               withEvent:(UIEvent *)event {
    [super touchesCancelled:touches withEvent:event];

    g_touchDown.store(false);
    g_touchTracking = false;
    g_pendingWheel.store(0.0f);
}

@end

// =====================================================
// MENU CONTROLLER
// =====================================================

@interface Menu () <MTKViewDelegate>

@property (nonatomic, strong) id<MTLDevice> device;
@property (nonatomic, strong) id<MTLCommandQueue> queue;
@property (nonatomic, strong) MTKView *mtk;

@end

@implementation Menu

// =====================================================
// INITIALIZATION
// =====================================================

- (instancetype)init {
    self = [super init];

    if (!self) {
        return nil;
    }

    std::lock_guard<std::recursive_mutex> lock(g_imguiMutex);

    _device = MTLCreateSystemDefaultDevice();

    if (!_device) {
        NSLog(@"[NOVA] Metal device unavailable");
        return self;
    }

    _queue = [_device newCommandQueue];

    if (!_queue) {
        NSLog(@"[NOVA] Metal command queue unavailable");
        return self;
    }

    if (!g_ctx) {
        IMGUI_CHECKVERSION();

        g_ctx = ImGui::CreateContext();

        if (!g_ctx) {
            NSLog(@"[NOVA] ImGui context creation failed");
            return self;
        }

        ImGui::SetCurrentContext(g_ctx);

        ImGui::StyleColorsDark();

        ImGuiIO& io = ImGui::GetIO();

        io.IniFilename = nullptr;
        io.LogFilename = nullptr;
        io.FontGlobalScale = 1.0f;

        ImFontConfig font;
        font.FontDataOwnedByAtlas = false;
        io.Fonts->AddFontFromMemoryTTF(
            (void *)nova_font,
            (int)(nova_font_end - nova_font),
            15.0f,
            &font
        );

        ApplyDesign(0);

        g_imgui = true;
    }

    ImGui::SetCurrentContext(g_ctx);

    if (!g_metal) {
        g_metal = ImGui_ImplMetal_Init(_device);
    }

    if (g_metal) {
        LoadPearlTextures(_device);
    }

    return self;
}

// =====================================================
// VIEW
// =====================================================

- (void)loadView {
    if (!self.device) {
        UIView *fallback =
            [[UIView alloc] initWithFrame:UIScreen.mainScreen.bounds];

        fallback.backgroundColor = UIColor.clearColor;
        self.view = fallback;

        return;
    }

    NOVAMTKView *view = [
        [NOVAMTKView alloc]
        initWithFrame:UIScreen.mainScreen.bounds
        device:self.device
    ];

    view.backgroundColor = UIColor.clearColor;
    view.clearColor = MTLClearColorMake(0, 0, 0, 0);
    view.opaque = NO;

    view.contentScaleFactor = UIScreen.mainScreen.scale;
    view.userInteractionEnabled = YES;
    view.multipleTouchEnabled = NO;

    view.delegate = self;

    view.paused = YES;
    view.enableSetNeedsDisplay = NO;
    view.preferredFramesPerSecond = 60;

    self.mtk = view;
    self.view = view;
}

- (void)viewDidLoad {
    [super viewDidLoad];

    self.view.backgroundColor = UIColor.clearColor;
}

// =====================================================
// SIZE
// =====================================================

- (void)mtkView:(MTKView *)view
 drawableSizeWillChange:(CGSize)size {
    (void)view;
    (void)size;
}

// =====================================================
// MAIN RENDER
// =====================================================

- (void)drawInMTKView:(MTKView *)view {
    if (!g_imgui ||
        !g_metal ||
        !g_ctx ||
        !self.queue) {
        return;
    }

    std::lock_guard<std::recursive_mutex> lock(g_imguiMutex);

    if (view.hidden) {
        return;
    }

    ImGui::SetCurrentContext(g_ctx);

    MTLRenderPassDescriptor *rp =
        view.currentRenderPassDescriptor;

    id<CAMetalDrawable> drawable =
        view.currentDrawable;

    if (!rp || !drawable) {
        return;
    }

    id<MTLCommandBuffer> cb =
        [self.queue commandBuffer];

    if (!cb) {
        return;
    }

    ImGui_ImplMetal_NewFrame(rp);

    ImGuiIO& io = ImGui::GetIO();

    io.DisplaySize = ImVec2(
        view.bounds.size.width,
        view.bounds.size.height
    );

    io.DisplayFramebufferScale = ImVec2(
        (float)view.contentScaleFactor,
        (float)view.contentScaleFactor
    );

    io.DeltaTime = 1.0f / 60.0f;

    // Apply touch input on the ImGui/Metal render thread.
    io.MousePos = ImVec2(
        g_touchX.load(),
        g_touchY.load()
    );

    // Во время анимации касания не принимаются.
    io.MouseDown[0] = g_anim >= 1.0f && g_touchDown.load();
    float wheel = g_pendingWheel.exchange(0.0f);
    io.MouseWheel = g_blockScroll ? 0.0f : wheel;
    g_blockScroll = false;

    ImGui::NewFrame();
    AnimateDesign();

    float time = (float)ImGui::GetTime();

    float screenW = io.DisplaySize.x;
    float screenH = io.DisplaySize.y;

    bool closePressed = false;

    if (isMenuOpen.load()) {
        float step = io.DeltaTime / 0.45f;
        g_anim = g_closing.load() ? fmaxf(0.0f, g_anim - step) : fminf(1.0f, g_anim + step);
        closePressed = DrawMenuWindow(screenW, screenH);
        DrawRipples();
    }

    // =================================================
    // FOV OVERLAY
    // =================================================

    if (show_silent && show_fov) {
        ImDrawList *bg =
            ImGui::GetBackgroundDrawList();

        ImVec2 center(
            screenW * 0.5f,
            screenH * 0.5f
        );

        bg->AddCircle(
            center,
            fov_radius,
            ColorU32(fovColor),
            128,
            2.0f
        );
    }

    // =================================================
    // METAL RENDER
    // =================================================

    ImGui::Render();

    if (isMenuOpen.load()) {
        ApplyGenie(ImGui::GetDrawData(), io.DisplaySize);
    }

    id<MTLRenderCommandEncoder> encoder =
        [cb renderCommandEncoderWithDescriptor:rp];

    if (!encoder) {
        [cb commit];
        return;
    }

    ImGui_ImplMetal_RenderDrawData(
        ImGui::GetDrawData(),
        cb,
        encoder
    );

    [encoder endEncoding];

    [cb presentDrawable:drawable];
    [cb commit];

    if (isMenuOpen.load() && g_anim >= 1.0f && !g_firstFrameLogged) {
        g_firstFrameLogged = true;
        NovaLog(@"меню отрисовано");
    }

    // =================================================
    // CLOSE MENU
    // =================================================

    if (closePressed) {
        g_closing.store(true);
    }

    // Прячем меню только когда анимация закрытия доиграла.
    if (g_closing.load() && g_anim <= 0.0f) {
        g_closing.store(false);
        isMenuOpen.store(false);

        g_touchDown.store(false);
        g_pendingWheel.store(0.0f);

        dispatch_async(
            dispatch_get_main_queue(),
            ^{
                UpdateOverlayVisibility(self);
            }
        );
    }
}

// =====================================================
// SHOW / HIDE
// =====================================================

+ (void)showMenu:(id)sender {
    (void)sender;
    NovaLog(@"showMenu: жест получен");

    dispatch_async(
        dispatch_get_main_queue(),
        ^{
            UIWindow *window = nil;

            if (@available(iOS 13.0, *)) {
                for (UIScene *scene in
                     UIApplication.sharedApplication.connectedScenes) {

                    if (![scene isKindOfClass:[UIWindowScene class]]) {
                        continue;
                    }

                    UIWindowScene *windowScene =
                        (UIWindowScene *)scene;

                    for (UIWindow *candidate in windowScene.windows) {
                        if (candidate.isKeyWindow) {
                            window = candidate;
                            break;
                        }
                    }

                    if (window) {
                        break;
                    }
                }
            }

            if (!window) {
                window =
                    UIApplication.sharedApplication.keyWindow;
            }

            if (!window) {
                window =
                    UIApplication.sharedApplication.windows.firstObject;
            }

            if (!window) {
                NovaLog(@"ошибка: нет активного окна");
                return;
            }

            if (!sharedMenu) {
                sharedMenu = [[Menu alloc] init];
            }

            if (!sharedMenu.device ||
                !sharedMenu.queue ||
                !g_imgui ||
                !g_metal) {

                NovaLog([NSString stringWithFormat:@"ошибка инициализации: device=%d queue=%d imgui=%d metal=%d",
                    sharedMenu.device != nil, sharedMenu.queue != nil, g_imgui, g_metal]);
                return;
            }

            UIView *menuView = sharedMenu.view;

            if (!menuView ||
                ![menuView isKindOfClass:[MTKView class]]) {

                NovaLog(@"ошибка: нет Metal view");
                return;
            }

            if (menuView.superview != window) {
                [menuView removeFromSuperview];

                menuView.frame = window.bounds;

                menuView.autoresizingMask =
                    UIViewAutoresizingFlexibleWidth |
                    UIViewAutoresizingFlexibleHeight;

                [window addSubview:menuView];
            }

            bool newState = !isMenuOpen.load() || g_closing.load();

            if (newState) {
                if (!isMenuOpen.load()) {
                    g_anim = 0.0f;
                }
                g_closing.store(false);
                isMenuOpen.store(true);
                g_firstFrameLogged = false;
            } else {
                g_closing.store(true);
            }

            sharedMenu.mtk.frame = window.bounds;

            if (newState) {
                [window bringSubviewToFront:menuView];

                g_touchDown.store(false);
                g_pendingWheel.store(0.0f);
                g_touchTracking = false;
            }

            UpdateOverlayVisibility(sharedMenu);
            NovaLog(newState ? @"меню открывается" : @"меню закрывается");
        }
    );
}

@end

// =====================================================
// EXTERNAL ENTRY POINT
// =====================================================

void setupMenu(void) {
    [Menu showMenu:nil];
}
