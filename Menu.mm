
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
#include <string.h>
#include <atomic>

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
static ImVec4 menuAccent = ImVec4(0.62f, 0.34f, 1.00f, 1.00f);

static bool isMenuOpen = false;
static int selectedTab = 0;

enum {
    kDesignNova = 0,
    kDesignCarbon = 1,
    kDesignNebula = 2,
    kDesignNeonMetal = 3
};

static int selectedDesign = kDesignNova;
static bool designPickerOpen = false;

// Diagnostics UI state
static bool diagnosticsExecuted = false;
static bool diagnosticsExpanded = true;

static Menu *sharedMenu = nil;

static ImGuiContext *g_ctx = nullptr;
static bool g_imgui = false;
static bool g_metal = false;

// Touch state
static CGPoint g_previousTouchPoint = CGPointZero;
static bool g_touchTracking = false;
static std::atomic<float> g_pendingWheel(0.0f);

// =====================================================
// COLORS
// =====================================================

static ImVec4 Darken(ImVec4 c, float amount) {
    return ImVec4(
        c.x * amount,
        c.y * amount,
        c.z * amount,
        c.w
    );
}

static ImVec4 Lighten(ImVec4 c, float amount) {
    return ImVec4(
        fminf(1.0f, c.x + amount),
        fminf(1.0f, c.y + amount),
        fminf(1.0f, c.z + amount),
        c.w
    );
}

static ImU32 ColorU32(ImVec4 c, float alpha = 1.0f) {
    return ImGui::ColorConvertFloat4ToU32(
        ImVec4(c.x, c.y, c.z, c.w * alpha)
    );
}

static ImVec4 DesignAccent(int design) {
    switch (design) {
        case kDesignCarbon:
            return ImVec4(0.20f, 0.78f, 1.00f, 1.00f);

        case kDesignNebula:
            return ImVec4(0.65f, 0.35f, 1.00f, 1.00f);

        case kDesignNeonMetal:
            return ImVec4(0.10f, 0.95f, 0.85f, 1.00f);

        default:
            return ImVec4(0.62f, 0.34f, 1.00f, 1.00f);
    }
}

// =====================================================
// ACCENT APPLICATION
// =====================================================

static void ApplyAccent(ImVec4 accent) {
    menuAccent = accent;

    ImGuiStyle& s = ImGui::GetStyle();

    s.Colors[ImGuiCol_Border] =
        ImVec4(accent.x, accent.y, accent.z, 0.48f);

    s.Colors[ImGuiCol_CheckMark] = accent;

    s.Colors[ImGuiCol_SliderGrab] =
        Darken(accent, 0.85f);

    s.Colors[ImGuiCol_SliderGrabActive] =
        Lighten(accent, 0.18f);

    s.Colors[ImGuiCol_Button] =
        Darken(accent, 0.32f);

    s.Colors[ImGuiCol_ButtonHovered] =
        Darken(accent, 0.18f);

    s.Colors[ImGuiCol_ButtonActive] = accent;

    s.Colors[ImGuiCol_Header] =
        Darken(accent, 0.30f);

    s.Colors[ImGuiCol_HeaderHovered] =
        Darken(accent, 0.15f);

    s.Colors[ImGuiCol_HeaderActive] = accent;

    s.Colors[ImGuiCol_Separator] =
        ImVec4(accent.x, accent.y, accent.z, 0.35f);

    s.Colors[ImGuiCol_ResizeGrip] =
        ImVec4(accent.x, accent.y, accent.z, 0.25f);

    s.Colors[ImGuiCol_ResizeGripHovered] =
        ImVec4(accent.x, accent.y, accent.z, 0.65f);

    s.Colors[ImGuiCol_ResizeGripActive] = accent;
}

// =====================================================
// DESIGN SYSTEM
// =====================================================

static void ApplyDesign(int design) {
    if (design < kDesignNova || design > kDesignNeonMetal) {
        design = kDesignNova;
    }

    selectedDesign = design;

    ImGuiStyle& s = ImGui::GetStyle();

    s.AntiAliasedLines = true;
    s.AntiAliasedFill = true;

    s.ScrollbarSize = 5.0f;
    s.GrabMinSize = 13.0f;
    s.IndentSpacing = 15.0f;

    s.WindowBorderSize = 1.0f;
    s.ChildBorderSize = 1.0f;
    s.FrameBorderSize = 0.0f;

    s.Colors[ImGuiCol_Text] =
        ImVec4(0.93f, 0.95f, 1.0f, 1.0f);

    s.Colors[ImGuiCol_TextDisabled] =
        ImVec4(0.43f, 0.48f, 0.59f, 1.0f);

    s.Colors[ImGuiCol_FrameBg] =
        ImVec4(0.075f, 0.085f, 0.12f, 1.0f);

    s.Colors[ImGuiCol_FrameBgHovered] =
        ImVec4(0.12f, 0.14f, 0.20f, 1.0f);

    s.Colors[ImGuiCol_FrameBgActive] =
        ImVec4(0.16f, 0.18f, 0.26f, 1.0f);

    if (design == kDesignNova) {
        s.WindowRounding = 17.0f;
        s.ChildRounding = 11.0f;
        s.FrameRounding = 7.0f;
        s.PopupRounding = 10.0f;
        s.GrabRounding = 7.0f;

        s.WindowPadding = ImVec2(14, 13);
        s.FramePadding = ImVec2(9, 7);
        s.ItemSpacing = ImVec2(8, 8);
        s.ItemInnerSpacing = ImVec2(7, 5);

        s.Colors[ImGuiCol_WindowBg] =
            ImVec4(0.018f, 0.024f, 0.043f, 0.99f);

        s.Colors[ImGuiCol_ChildBg] =
            ImVec4(0.035f, 0.045f, 0.070f, 0.98f);
    }
    else if (design == kDesignCarbon) {
        s.WindowRounding = 7.0f;
        s.ChildRounding = 5.0f;
        s.FrameRounding = 4.0f;
        s.PopupRounding = 5.0f;
        s.GrabRounding = 4.0f;

        s.WindowPadding = ImVec2(13, 12);
        s.FramePadding = ImVec2(8, 6);
        s.ItemSpacing = ImVec2(7, 7);
        s.ItemInnerSpacing = ImVec2(6, 4);

        s.Colors[ImGuiCol_WindowBg] =
            ImVec4(0.018f, 0.023f, 0.030f, 0.99f);

        s.Colors[ImGuiCol_ChildBg] =
            ImVec4(0.035f, 0.045f, 0.055f, 0.99f);
    }
    else if (design == kDesignNebula) {
        s.WindowRounding = 21.0f;
        s.ChildRounding = 14.0f;
        s.FrameRounding = 9.0f;
        s.PopupRounding = 12.0f;
        s.GrabRounding = 8.0f;

        s.WindowPadding = ImVec2(14, 13);
        s.FramePadding = ImVec2(9, 7);
        s.ItemSpacing = ImVec2(8, 8);
        s.ItemInnerSpacing = ImVec2(7, 5);

        s.Colors[ImGuiCol_WindowBg] =
            ImVec4(0.035f, 0.018f, 0.075f, 0.99f);

        s.Colors[ImGuiCol_ChildBg] =
            ImVec4(0.065f, 0.035f, 0.115f, 0.98f);
    }
    else {
        s.WindowRounding = 12.0f;
        s.ChildRounding = 7.0f;
        s.FrameRounding = 5.0f;
        s.PopupRounding = 7.0f;
        s.GrabRounding = 5.0f;

        s.WindowPadding = ImVec2(13, 12);
        s.FramePadding = ImVec2(8, 6);
        s.ItemSpacing = ImVec2(7, 7);
        s.ItemInnerSpacing = ImVec2(6, 4);

        s.Colors[ImGuiCol_WindowBg] =
            ImVec4(0.018f, 0.035f, 0.045f, 0.99f);

        s.Colors[ImGuiCol_ChildBg] =
            ImVec4(0.035f, 0.060f, 0.070f, 0.99f);
    }

    // Every theme uses the same accent pipeline.
    // The selected color controls the entire interface.
    ApplyAccent(DesignAccent(design));
}

// =====================================================
// COLOR SQUARE + SPECTRUM
// =====================================================

static bool ColorSquare(const char *id, ImVec4 *color) {
    if (!color) return false;

    ImVec4 before = *color;

    ImGui::PushID(id);

    if (ImGui::ColorButton(
        "##color_square",
        *color,
        ImGuiColorEditFlags_NoTooltip |
        ImGuiColorEditFlags_NoDragDrop,
        ImVec2(29.0f, 27.0f)
    )) {
        ImGui::OpenPopup("COLOR_PICKER");
    }

    if (ImGui::BeginPopup("COLOR_PICKER")) {
        ImGui::TextColored(menuAccent, "%s", id);
        ImGui::Separator();

        ImGui::ColorPicker4(
            "##spectrum",
            (float *)color,
            ImGuiColorEditFlags_AlphaBar |
            ImGuiColorEditFlags_PickerHueWheel |
            ImGuiColorEditFlags_DisplayRGB
        );

        ImGui::EndPopup();
    }

    ImGui::PopID();

    return
        before.x != color->x ||
        before.y != color->y ||
        before.z != color->z ||
        before.w != color->w;
}

// =====================================================
// GRAPHICS: NOVA
// =====================================================

static void DrawWave(
    ImDrawList *draw,
    ImVec2 origin,
    float width,
    float height,
    float time,
    ImVec4 color
) {
    if (!draw || width <= 0.0f) return;

    const int segments = 70;

    for (int wave = 0; wave < 3; wave++) {
        ImVec2 previous;

        float phase = time * (0.75f + wave * 0.22f);
        float amplitude = height * (0.15f + wave * 0.04f);
        float baseline = origin.y + height * (0.38f + wave * 0.22f);

        ImVec4 waveColor = color;
        waveColor.w = 0.30f - wave * 0.06f;

        for (int i = 0; i <= segments; i++) {
            float x = width * ((float)i / segments);

            float y =
                sinf((x / width) * 8.0f + phase + wave) * amplitude +
                sinf((x / width) * 4.0f - phase * 0.7f) *
                amplitude * 0.35f;

            ImVec2 current(origin.x + x, baseline + y);

            if (i > 0) {
                draw->AddLine(
                    previous,
                    current,
                    ColorU32(waveColor),
                    1.3f
                );
            }

            previous = current;
        }
    }
}

static void DrawNetwork(
    ImDrawList *draw,
    ImVec2 origin,
    float width,
    float height,
    float time,
    ImVec4 color
) {
    if (!draw || width <= 0 || height <= 0) return;

    const int count = 13;
    ImVec2 points[count];

    for (int i = 0; i < count; i++) {
        float seed = (float)i * 1.73f;

        float x = origin.x +
            fmodf(
                i * 59.0f + sinf(time * 0.45f + seed) * 20.0f,
                fmaxf(width, 1.0f)
            );

        float y = origin.y +
            fmodf(
                i * 27.0f + cosf(time * 0.60f + seed) * 17.0f,
                fmaxf(height, 1.0f)
            );

        points[i] = ImVec2(x, y);
    }

    const float maxDistance = 68.0f;

    for (int i = 0; i < count; i++) {
        for (int j = i + 1; j < count; j++) {
            float dx = points[i].x - points[j].x;
            float dy = points[i].y - points[j].y;
            float distance = sqrtf(dx * dx + dy * dy);

            if (distance < maxDistance) {
                ImVec4 lineColor = color;
                lineColor.w =
                    (1.0f - distance / maxDistance) * 0.30f;

                draw->AddLine(
                    points[i],
                    points[j],
                    ColorU32(lineColor),
                    1.0f
                );
            }
        }
    }

    for (int i = 0; i < count; i++) {
        float pulse = 0.5f + 0.5f * sinf(time * 2.0f + i);

        draw->AddCircleFilled(
            points[i],
            1.5f + pulse,
            ColorU32(Lighten(color, pulse * 0.20f), 0.8f)
        );
    }
}

static void DrawNovaHeader(
    ImDrawList *draw,
    ImVec2 pos,
    float width,
    float height,
    float time
) {
    DrawNetwork(
        draw,
        ImVec2(pos.x + width * 0.48f, pos.y + 2.0f),
        width * 0.48f,
        height,
        time,
        menuAccent
    );

    DrawWave(
        draw,
        ImVec2(pos.x + width * 0.04f, pos.y),
        width * 0.52f,
        height,
        time,
        menuAccent
    );

    ImVec2 center(
        pos.x + width - 25.0f,
        pos.y + height * 0.5f
    );

    float pulse = 0.5f + 0.5f * sinf(time * 2.2f);

    for (int i = 0; i < 3; i++) {
        draw->AddCircle(
            center,
            9.0f + i * 6.0f + pulse * 2.0f,
            ColorU32(menuAccent, 0.20f - i * 0.04f),
            40,
            1.1f
        );
    }

    draw->AddCircleFilled(
        center,
        3.5f + pulse,
        ColorU32(Lighten(menuAccent, 0.2f))
    );
}

// =====================================================
// GRAPHICS: CARBON
// =====================================================

static void DrawCarbonHeader(
    ImDrawList *draw,
    ImVec2 pos,
    float width,
    float height,
    float time
) {
    if (!draw || width <= 0.0f) return;

    ImVec4 accent = menuAccent;

    for (int i = 0; i < 9; i++) {
        float x = pos.x + width * i / 8.0f;

        draw->AddLine(
            ImVec2(x, pos.y),
            ImVec2(x, pos.y + height),
            ColorU32(accent, 0.10f),
            1.0f
        );
    }

    for (int i = 0; i < 4; i++) {
        float y = pos.y + height * i / 3.0f;

        draw->AddLine(
            ImVec2(pos.x, y),
            ImVec2(pos.x + width, y),
            ColorU32(accent, 0.10f),
            1.0f
        );
    }

    float sweep = 0.5f + 0.5f * sinf(time * 0.8f);
    float sx = pos.x + width * sweep;

    draw->AddRectFilled(
        ImVec2(sx - 18.0f, pos.y),
        ImVec2(sx + 18.0f, pos.y + height),
        ColorU32(accent, 0.07f)
    );

    draw->AddLine(
        ImVec2(sx, pos.y),
        ImVec2(sx, pos.y + height),
        ColorU32(accent, 0.75f),
        1.6f
    );

    for (int i = 0; i < 5; i++) {
        float pulse = 0.4f + 0.6f *
            sinf(time * 2.0f + i * 0.7f);

        draw->AddCircleFilled(
            ImVec2(
                pos.x + 12.0f + i * 9.0f,
                pos.y + height - 8.0f
            ),
            1.8f,
            ColorU32(accent, pulse)
        );
    }

    ImVec2 center(
        pos.x + width - 27.0f,
        pos.y + height * 0.5f
    );

    draw->AddCircle(
        center,
        13.0f,
        ColorU32(accent, 0.35f),
        32,
        1.0f
    );

    draw->AddCircle(
        center,
        7.0f,
        ColorU32(accent, 0.8f),
        32,
        1.5f
    );

    draw->AddCircleFilled(
        center,
        2.5f,
        ColorU32(accent)
    );
}

// =====================================================
// GRAPHICS: NEBULA
// =====================================================

static void DrawNebulaHeader(
    ImDrawList *draw,
    ImVec2 pos,
    float width,
    float height,
    float time
) {
    if (!draw || width <= 0.0f) return;

    ImVec4 accent = menuAccent;
    ImVec4 secondary = Lighten(menuAccent, 0.20f);

    for (int i = 0; i < 5; i++) {
        float seed = i * 1.7f;

        float x = pos.x + width *
            (0.15f + 0.18f * i +
             0.04f * sinf(time * 0.35f + seed));

        float y = pos.y + height *
            (0.5f + 0.25f * sinf(time * 0.4f + seed));

        ImVec4 cloud = i % 2 == 0 ? accent : secondary;

        for (int ring = 5; ring >= 1; ring--) {
            draw->AddCircleFilled(
                ImVec2(x, y),
                5.0f + ring * 8.0f,
                ColorU32(cloud, 0.025f + ring * 0.003f),
                40
            );
        }
    }

    for (int i = 0; i < 38; i++) {
        float seed = i * 7.13f;

        float x = pos.x + fmodf(seed * 31.0f, width);
        float y = pos.y + fmodf(seed * 17.0f, height);

        float twinkle =
            0.3f + 0.7f *
            (0.5f + 0.5f * sinf(time * 2.0f + seed));

        draw->AddCircleFilled(
            ImVec2(x, y),
            0.7f + twinkle,
            ColorU32(
                Lighten(accent, 0.30f),
                twinkle
            )
        );
    }

    ImVec2 center(
        pos.x + width - 28.0f,
        pos.y + height * 0.5f
    );

    draw->AddCircle(
        center,
        15.0f,
        ColorU32(accent, 0.5f),
        48,
        1.0f
    );

    draw->AddCircle(
        center,
        9.0f,
        ColorU32(secondary, 0.8f),
        48,
        1.2f
    );

    float angle = time * 1.5f;

    draw->AddCircleFilled(
        ImVec2(
            center.x + cosf(angle) * 15.0f,
            center.y + sinf(angle) * 15.0f
        ),
        2.2f,
        ColorU32(ImVec4(1, 1, 1, 1))
    );

    draw->AddCircleFilled(
        center,
        3.0f,
        ColorU32(accent)
    );
}

// =====================================================
// GRAPHICS: NEON METAL
// =====================================================

static void DrawNeonMetalHeader(
    ImDrawList *draw,
    ImVec2 pos,
    float width,
    float height,
    float time
) {
    if (!draw || width <= 0.0f || height <= 0.0f) return;

    ImVec4 accent = menuAccent;
    ImVec4 secondary = Lighten(menuAccent, 0.18f);

    draw->AddRectFilled(
        pos,
        ImVec2(pos.x + width, pos.y + height),
        IM_COL32(10, 23, 29, 110),
        5.0f
    );

    for (int i = 0; i < 5; i++) {
        float y = pos.y + height * i / 4.0f;

        draw->AddLine(
            ImVec2(pos.x, y),
            ImVec2(pos.x + width, y),
            ColorU32(accent, 0.12f),
            1.0f
        );
    }

    for (int i = 0; i < 7; i++) {
        float x = pos.x + 18.0f + i * 29.0f;

        draw->AddLine(
            ImVec2(x, pos.y + 3.0f),
            ImVec2(x + 12.0f, pos.y + height - 3.0f),
            ColorU32(accent, 0.10f),
            1.0f
        );
    }

    float sweep = 0.5f + 0.5f * sinf(time * 0.85f);
    float sx = pos.x + width * sweep;

    draw->AddRectFilled(
        ImVec2(sx - 20.0f, pos.y),
        ImVec2(sx + 20.0f, pos.y + height),
        ColorU32(accent, 0.055f)
    );

    draw->AddRectFilled(
        ImVec2(sx - 5.0f, pos.y),
        ImVec2(sx + 5.0f, pos.y + height),
        ColorU32(accent, 0.08f)
    );

    draw->AddLine(
        ImVec2(sx, pos.y),
        ImVec2(sx, pos.y + height),
        ColorU32(accent, 0.9f),
        1.4f
    );

    float pulse = 0.55f + 0.45f * sinf(time * 2.5f);

    draw->AddCircleFilled(
        ImVec2(pos.x + 12.0f, pos.y + height * 0.5f),
        3.0f,
        ColorU32(accent, pulse)
    );

    draw->AddCircle(
        ImVec2(pos.x + 12.0f, pos.y + height * 0.5f),
        7.0f,
        ColorU32(accent, 0.22f),
        24,
        1.0f
    );

    ImVec2 center(
        pos.x + width - 27.0f,
        pos.y + height * 0.5f
    );

    draw->AddCircle(
        center,
        15.0f,
        ColorU32(accent, 0.32f),
        48,
        1.1f
    );

    draw->AddCircle(
        center,
        10.0f,
        ColorU32(secondary, 0.65f),
        48,
        1.4f
    );

    draw->AddCircle(
        center,
        5.0f,
        ColorU32(accent, 0.9f),
        32,
        1.5f
    );

    float angle = time * 1.8f;

    draw->AddCircleFilled(
        ImVec2(
            center.x + cosf(angle) * 15.0f,
            center.y + sinf(angle) * 15.0f
        ),
        2.0f,
        ColorU32(ImVec4(1, 1, 1, 1))
    );

    for (int i = 0; i < 4; i++) {
        float barPulse =
            0.3f + 0.7f *
            (0.5f + 0.5f * sinf(time * 2.0f + i));

        draw->AddRectFilled(
            ImVec2(
                pos.x + 22.0f + i * 9.0f,
                pos.y + height - 5.0f
            ),
            ImVec2(
                pos.x + 27.0f + i * 9.0f,
                pos.y + height - 3.0f
            ),
            ColorU32(accent, barPulse)
        );
    }

    draw->AddRect(
        pos,
        ImVec2(pos.x + width, pos.y + height),
        ColorU32(accent, 0.28f),
        5.0f,
        0,
        1.0f
    );
}

// =====================================================
// HEADER GRAPHICS
// =====================================================

static void DrawHeaderGraphics(
    ImDrawList *draw,
    ImVec2 pos,
    float width,
    float height,
    float time
) {
    if (!draw || width <= 0.0f) return;

    switch (selectedDesign) {
        case kDesignCarbon:
            DrawCarbonHeader(draw, pos, width, height, time);
            break;

        case kDesignNebula:
            DrawNebulaHeader(draw, pos, width, height, time);
            break;

        case kDesignNeonMetal:
            DrawNeonMetalHeader(draw, pos, width, height, time);
            break;

        default:
            DrawNovaHeader(draw, pos, width, height, time);
            break;
    }
}

// =====================================================
// UI HELPERS
// =====================================================

static void TabButton(
    const char *label,
    int index,
    float width
) {
    bool active = selectedTab == index;

    if (active) {
        ImGui::PushStyleColor(ImGuiCol_Button, menuAccent);
        ImGui::PushStyleColor(
            ImGuiCol_Text,
            ImVec4(1, 1, 1, 1)
        );
    }
    else {
        ImGui::PushStyleColor(
            ImGuiCol_Button,
            ImVec4(0.055f, 0.070f, 0.100f, 1.0f)
        );
    }

    if (ImGui::Button(label, ImVec2(width, 34.0f))) {
        selectedTab = index;
    }

    ImGui::PopStyleColor(active ? 2 : 1);
}

static void SectionTitle(
    const char *title,
    const char *subtitle
) {
    ImGui::TextColored(menuAccent, "%s", title);

    if (subtitle) {
        ImGui::TextDisabled("%s", subtitle);
    }

    ImGui::Spacing();
}

static void FeatureCard(
    const char *title,
    const char *description,
    bool *enabled,
    ImVec4 *color
) {
    ImGui::PushStyleVar(
        ImGuiStyleVar_ChildRounding,
        9.0f
    );

    ImGui::PushStyleColor(
        ImGuiCol_ChildBg,
        ImVec4(0.055f, 0.065f, 0.095f, 0.96f)
    );

    float cardHeight = color ? 76.0f : 58.0f;

    ImGui::BeginChild(
        title,
        ImVec2(0, cardHeight),
        true
    );

    ImGui::Checkbox(title, enabled);

    if (color) {
        ImGui::SameLine();

        ImGui::SetCursorPosX(
            ImGui::GetWindowWidth() - 43.0f
        );

        ColorSquare(title, color);
    }

    ImGui::TextDisabled("%s", description);

    ImGui::EndChild();

    ImGui::PopStyleColor();
    ImGui::PopStyleVar();

    ImGui::Spacing();
}

static void StatusLine(
    const char *name,
    bool status,
    const char *detail
) {
    ImGui::Bullet();

    ImGui::SameLine();

    ImGui::Text("%s", name);

    ImGui::SameLine(
        ImGui::GetWindowContentRegionMax().x - 82.0f
    );

    ImGui::TextColored(
        status
            ? ImVec4(0.30f, 0.88f, 0.58f, 1.0f)
            : ImVec4(1.0f, 0.35f, 0.38f, 1.0f),
        "%s",
        status ? "READY" : "NOT READY"
    );

    if (detail && detail[0]) {
        ImGui::Indent(15.0f);
        ImGui::TextDisabled("%s", detail);
        ImGui::Unindent(15.0f);
    }
}

// =====================================================
// TOUCH INPUT
// =====================================================

@interface NOVAMTKView : MTKView
@end

@implementation NOVAMTKView

- (void)updateTouch:(NSSet<UITouch *> *)touches {
    if (!g_ctx || touches.count == 0) return;

    ImGui::SetCurrentContext(g_ctx);

    UITouch *touch = touches.anyObject;
    if (!touch) return;

    CGPoint point = [touch locationInView:self];

    ImGuiIO& io = ImGui::GetIO();

    io.MousePos = ImVec2(
        (float)point.x,
        (float)point.y
    );
}

- (void)touchesBegan:(NSSet<UITouch *> *)touches
           withEvent:(UIEvent *)event {
    [super touchesBegan:touches withEvent:event];

    [self updateTouch:touches];

    UITouch *touch = touches.anyObject;

    if (touch) {
        g_previousTouchPoint = [touch locationInView:self];
        g_touchTracking = true;
    }

    g_pendingWheel.store(0.0f);

    if (g_ctx) {
        ImGui::SetCurrentContext(g_ctx);
        ImGui::GetIO().MouseDown[0] = true;
    }
}

- (void)touchesMoved:(NSSet<UITouch *> *)touches
           withEvent:(UIEvent *)event {
    [super touchesMoved:touches withEvent:event];

    [self updateTouch:touches];

    if (!g_ctx || !g_touchTracking) return;

    UITouch *touch = touches.anyObject;
    if (!touch) return;

    CGPoint point = [touch locationInView:self];

    float deltaY = (float)(
        point.y - g_previousTouchPoint.y
    );

    if (fabsf(deltaY) > 0.5f) {
        float oldValue = g_pendingWheel.load();
        float newValue = 0.0f;

        do {
            newValue = oldValue - deltaY / 45.0f;

            if (newValue > 4.0f) newValue = 4.0f;
            if (newValue < -4.0f) newValue = -4.0f;

        } while (
            !g_pendingWheel.compare_exchange_weak(
                oldValue,
                newValue
            )
        );
    }

    g_previousTouchPoint = point;
}

- (void)touchesEnded:(NSSet<UITouch *> *)touches
           withEvent:(UIEvent *)event {
    [super touchesEnded:touches withEvent:event];

    [self updateTouch:touches];

    g_touchTracking = false;

    if (g_ctx) {
        ImGui::SetCurrentContext(g_ctx);
        ImGui::GetIO().MouseDown[0] = false;
    }
}

- (void)touchesCancelled:(NSSet<UITouch *> *)touches
               withEvent:(UIEvent *)event {
    [super touchesCancelled:touches withEvent:event];

    g_touchTracking = false;
    g_pendingWheel.store(0.0f);

    if (g_ctx) {
        ImGui::SetCurrentContext(g_ctx);
        ImGui::GetIO().MouseDown[0] = false;
    }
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

    if (!self) return nil;

    _device = MTLCreateSystemDefaultDevice();

    if (!_device) return self;

    _queue = [_device newCommandQueue];

    if (!_queue) return self;

    if (!g_ctx) {
        IMGUI_CHECKVERSION();

        g_ctx = ImGui::CreateContext();

        if (!g_ctx) return self;

        ImGui::SetCurrentContext(g_ctx);

        ImGui::StyleColorsDark();

        ImGuiIO& io = ImGui::GetIO();

        io.IniFilename = nullptr;
        io.LogFilename = nullptr;
        io.FontGlobalScale = 1.0f;

        ApplyDesign(kDesignNova);

        g_imgui = true;
    }

    ImGui::SetCurrentContext(g_ctx);

    if (!g_metal) {
        g_metal = ImGui_ImplMetal_Init(_device);
    }

    return self;
}

// =====================================================
// VIEW
// =====================================================

- (void)loadView {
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
// SIZE CHANGE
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
    if (!g_imgui || !g_metal || !g_ctx || !self.queue) {
        return;
    }

    if (view.hidden || !isMenuOpen) {
        return;
    }

    ImGui::SetCurrentContext(g_ctx);

    MTLRenderPassDescriptor *rp =
        view.currentRenderPassDescriptor;

    id<CAMetalDrawable> drawable =
        view.currentDrawable;

    if (!rp || !drawable) return;

    id<MTLCommandBuffer> cb =
        [self.queue commandBuffer];

    if (!cb) return;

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

    // Consume touch wheel movement atomically.
    io.MouseWheel = g_pendingWheel.exchange(0.0f);

    ImGui::NewFrame();

    float time = (float)ImGui::GetTime();

    float screenW = io.DisplaySize.x;
    float screenH = io.DisplaySize.y;

    float winW = fminf(430.0f, screenW * 0.91f);
    float winH = fminf(620.0f, screenH * 0.82f);

    winW = fmaxf(
        260.0f,
        fminf(winW, screenW - 16.0f)
    );

    winH = fmaxf(
        350.0f,
        fminf(winH, screenH - 28.0f)
    );

    ImGui::SetNextWindowSize(
        ImVec2(winW, winH),
        ImGuiCond_Always
    );

    ImGui::SetNextWindowPos(
        ImVec2(
            (screenW - winW) * 0.5f,
            (screenH - winH) * 0.5f
        ),
        ImGuiCond_Always
    );

    ImGui::Begin(
        "NOVA",
        nullptr,
        ImGuiWindowFlags_NoResize |
        ImGuiWindowFlags_NoCollapse |
        ImGuiWindowFlags_NoTitleBar |
        ImGuiWindowFlags_NoSavedSettings
    );

    // =================================================
    // BACKGROUND GRAPHICS
    // =================================================

    ImDrawList *windowDraw =
        ImGui::GetWindowDrawList();

    ImVec2 windowPos =
        ImGui::GetWindowPos();

    ImVec2 windowSize =
        ImGui::GetWindowSize();

    DrawHeaderGraphics(
        windowDraw,
        ImVec2(windowPos.x + 12.0f, windowPos.y + 3.0f),
        windowSize.x - 24.0f,
        34.0f,
        time
    );

    // Small accent strip
    windowDraw->AddRectFilled(
        ImVec2(
            windowPos.x + 14.0f,
            windowPos.y + 39.0f
        ),
        ImVec2(
            windowPos.x + windowSize.x - 14.0f,
            windowPos.y + 41.0f
        ),
        ColorU32(menuAccent, 0.45f),
        2.0f
    );

    // =================================================
    // HEADER
    // =================================================

    ImGui::TextColored(menuAccent, "NOVA");

    ImGui::SameLine();

    ImGui::TextDisabled("/ NEURAL INTERFACE");

    ImGui::SameLine(
        ImGui::GetWindowContentRegionMax().x - 34.0f
    );

    bool closePressed =
        ImGui::Button("X", ImVec2(27, 25));

    ImGui::Separator();
    ImGui::Spacing();

    // =================================================
    // NAVIGATION
    // =================================================

    float tabSpacing =
        ImGui::GetStyle().ItemSpacing.x;

    float tabWidth =
        (ImGui::GetContentRegionAvail().x -
         tabSpacing * 2.0f) / 3.0f;

    TabButton("VISUALS", 0, tabWidth);

    ImGui::SameLine();

    TabButton("AIM", 1, tabWidth);

    ImGui::SameLine();

    TabButton("SETTINGS", 2, tabWidth);

    ImGui::Spacing();
    ImGui::Separator();
    ImGui::Spacing();

    // =================================================
    // SCROLLABLE CONTENT
    // =================================================

    ImGui::BeginChild(
        "NOVA_CONTENT",
        ImVec2(0, 0),
        false,
        ImGuiWindowFlags_NoScrollbar
    );

    // =================================================
    // VISUALS
    // =================================================

    if (selectedTab == 0) {
        SectionTitle(
            "VISUAL SYSTEM",
            "Customize visual appearance"
        );

        FeatureCard(
            "Wallhack (ESP)",
            "Wallhack visual feature",
            &show_wh,
            &wallhackColor
        );

        FeatureCard(
            "Skeleton",
            "Skeleton visibility and color",
            &show_skeleton,
            &skeletonColor
        );

        ImGui::Spacing();

        ImGui::TextColored(
            menuAccent,
            "LIVE PREVIEW"
        );

        ImVec2 p = ImGui::GetCursorScreenPos();

        float previewW =
            ImGui::GetContentRegionAvail().x;

        ImDrawList *draw =
            ImGui::GetWindowDrawList();

        ImVec2 a(p.x, p.y + 3.0f);
        ImVec2 b(p.x + previewW, p.y + 108.0f);

        draw->AddRectFilled(
            a,
            b,
            IM_COL32(12, 16, 29, 255),
            9.0f
        );

        draw->AddRect(
            a,
            b,
            ColorU32(menuAccent, 0.30f),
            9.0f,
            0,
            1.0f
        );

        if (show_wh) {
            draw->AddRect(
                ImVec2(a.x + 10, a.y + 14),
                ImVec2(a.x + 90, a.y + 58),
                ColorU32(wallhackColor),
                5.0f,
                0,
                2.0f
            );

            draw->AddText(
                ImVec2(a.x + 15, a.y + 65),
                ColorU32(wallhackColor),
                "ESP ACTIVE"
            );
        }
        else {
            draw->AddText(
                ImVec2(a.x + 15, a.y + 30),
                IM_COL32(105, 115, 140, 255),
                "ESP DISABLED"
            );
        }

        if (show_skeleton) {
            ImVec2 center(
                a.x + previewW * 0.68f,
                a.y + 55.0f
            );

            draw->AddCircle(
                ImVec2(center.x, center.y - 29),
                7.0f,
                ColorU32(skeletonColor),
                24,
                1.8f
            );

            draw->AddLine(
                ImVec2(center.x, center.y - 22),
                ImVec2(center.x, center.y + 12),
                ColorU32(skeletonColor),
                1.8f
            );

            draw->AddLine(
                ImVec2(center.x, center.y - 9),
                ImVec2(center.x - 17, center.y + 2),
                ColorU32(skeletonColor),
                1.8f
            );

            draw->AddLine(
                ImVec2(center.x, center.y - 9),
                ImVec2(center.x + 17, center.y + 2),
                ColorU32(skeletonColor),
                1.8f
            );

            draw->AddLine(
                ImVec2(center.x, center.y + 12),
                ImVec2(center.x - 13, center.y + 40),
                ColorU32(skeletonColor),
                1.8f
            );

            draw->AddLine(
                ImVec2(center.x, center.y + 12),
                ImVec2(center.x + 13, center.y + 40),
                ColorU32(skeletonColor),
                1.8f
            );
        }

        ImGui::Dummy(
            ImVec2(previewW, 115.0f)
        );
    }

    // =================================================
    // AIM
    // =================================================

    else if (selectedTab == 1) {
        SectionTitle(
            "AIM CONTROL",
            "Aim interface configuration"
        );

        ImGui::PushStyleColor(
            ImGuiCol_ChildBg,
            ImVec4(0.055f, 0.065f, 0.095f, 0.96f)
        );

        float aimCardHeight =
            show_aimbot ? 155.0f : 65.0f;

        ImGui::BeginChild(
            "AIMBOT_CARD",
            ImVec2(0, aimCardHeight),
            true
        );

        ImGui::Checkbox(
            "Aimbot",
            &show_aimbot
        );

        ImGui::TextDisabled(
            "Aimbot interface switch"
        );

        if (show_aimbot) {
            ImGui::Spacing();
            ImGui::Separator();
            ImGui::Spacing();

            ImGui::TextColored(
                menuAccent,
                "AIM RADIUS"
            );

            ImGui::Text(
                "Radius: %.0f",
                aim_radius
            );

            ImGui::SetNextItemWidth(-1.0f);

            ImGui::SliderFloat(
                "##AIM_RADIUS",
                &aim_radius,
                5.0f,
                150.0f,
                "%.0f px"
            );
        }

        ImGui::EndChild();

        ImGui::Spacing();

        ImGui::BeginChild(
            "SILENT_CARD",
            ImVec2(0, show_silent ? 205.0f : 65.0f),
            true
        );

        ImGui::Checkbox(
            "Silent Aim",
            &show_silent
        );

        ImGui::TextDisabled(
            "Silent Aim interface switch"
        );

        if (show_silent) {
            ImGui::Spacing();
            ImGui::Separator();
            ImGui::Spacing();

            ImGui::TextColored(
                menuAccent,
                "FOV CONFIGURATION"
            );

            ImGui::Spacing();

            ImGui::Checkbox(
                "Show FOV",
                &show_fov
            );

            ImGui::Spacing();

            ImGui::Text(
                "FOV Radius: %.0f",
                fov_radius
            );

            ImGui::SetNextItemWidth(-1.0f);

            ImGui::SliderFloat(
                "##FOV_RADIUS",
                &fov_radius,
                5.0f,
                150.0f,
                "%.0f px"
            );

            ImGui::Spacing();

            ImGui::Text("FOV COLOR");

            ImGui::SameLine();

            ColorSquare(
                "FOV spectrum",
                &fovColor
            );
        }

        ImGui::EndChild();

        ImGui::PopStyleColor();

        ImGui::Spacing();

        ImGui::TextColored(
            menuAccent,
            "AIM PREVIEW"
        );

        ImVec2 previewPos =
            ImGui::GetCursorScreenPos();

        float previewWidth =
            ImGui::GetContentRegionAvail().x;

        ImDrawList *previewDraw =
            ImGui::GetWindowDrawList();

        ImVec2 previewCenter(
            previewPos.x + previewWidth * 0.5f,
            previewPos.y + 65.0f
        );

        previewDraw->AddRectFilled(
            ImVec2(previewPos.x, previewPos.y),
            ImVec2(
                previewPos.x + previewWidth,
                previewPos.y + 130.0f
            ),
            IM_COL32(10, 14, 25, 255),
            9.0f
        );

        previewDraw->AddRect(
            ImVec2(previewPos.x, previewPos.y),
            ImVec2(
                previewPos.x + previewWidth,
                previewPos.y + 130.0f
            ),
            ColorU32(menuAccent, 0.28f),
            9.0f
        );

        if (show_aimbot) {
            previewDraw->AddCircle(
                previewCenter,
                aim_radius,
                ColorU32(menuAccent, 0.85f),
                64,
                1.8f
            );
        }

        if (show_silent && show_fov) {
            previewDraw->AddCircle(
                previewCenter,
                fov_radius,
                ColorU32(fovColor, 0.95f),
                64,
                2.0f
            );
        }

        previewDraw->AddCircleFilled(
            previewCenter,
            2.5f,
            ColorU32(menuAccent)
        );

        if (!show_aimbot && !show_silent) {
            previewDraw->AddText(
                ImVec2(
                    previewPos.x + 13.0f,
                    previewPos.y + 57.0f
                ),
                IM_COL32(115, 125, 150, 255),
                "AIM SYSTEM DISABLED"
            );
        }

        ImGui::Dummy(
            ImVec2(previewWidth, 137.0f)
        );
    }

    // =================================================
    // SETTINGS
    // =================================================

    else if (selectedTab == 2) {
        SectionTitle(
            "PERSONALIZATION",
            "Build your own NOVA atmosphere"
        );

        ImGui::TextColored(
            menuAccent,
            "INTERFACE DESIGN"
        );

        const char *currentDesign =
            selectedDesign == kDesignNova ? "NOVA" :
            selectedDesign == kDesignCarbon ? "CARBON" :
            selectedDesign == kDesignNebula ? "NEBULA" :
            "NEON METAL";

        ImGui::TextDisabled(
            "Current: %s",
            currentDesign
        );

        ImGui::Spacing();

        if (ImGui::Button(
            designPickerOpen
                ? "CLOSE DESIGN SELECTOR"
                : "CHANGE DESIGN",
            ImVec2(-1.0f, 36.0f)
        )) {
            designPickerOpen = !designPickerOpen;
        }

        if (designPickerOpen) {
            ImGui::Spacing();

            const char *names[] = {
                "NOVA",
                "CARBON",
                "NEBULA",
                "NEON METAL"
            };

            const float spacing = 8.0f;

            float availableWidth =
                ImGui::GetContentRegionAvail().x;

            float cardWidth =
                (availableWidth - spacing) * 0.5f;

            const float cardHeight = 44.0f;

            for (int i = 0; i < 4; i++) {
                if (i == 1 || i == 3) {
                    ImGui::SameLine(0.0f, spacing);
                }

                bool active = selectedDesign == i;
                ImVec4 accent = DesignAccent(i);

                ImGui::PushID(i);

                ImGui::PushStyleColor(
                    ImGuiCol_Button,
                    active
                        ? Darken(accent, 0.65f)
                        : ImVec4(0.065f, 0.080f, 0.105f, 1.0f)
                );

                ImGui::PushStyleColor(
                    ImGuiCol_ButtonHovered,
                    Darken(accent, 0.35f)
                );

                ImGui::PushStyleColor(
                    ImGuiCol_ButtonActive,
                    accent
                );

                ImGui::PushStyleColor(
                    ImGuiCol_Border,
                    active
                        ? accent
                        : ImVec4(0.18f, 0.22f, 0.28f, 0.8f)
                );

                ImGui::PushStyleVar(
                    ImGuiStyleVar_FrameBorderSize,
                    active ? 1.2f : 0.5f
                );

                if (ImGui::Button(
                    names[i],
                    ImVec2(cardWidth, cardHeight)
                )) {
                    ApplyDesign(i);
                    designPickerOpen = false;
                }

                ImGui::PopStyleVar();
                ImGui::PopStyleColor(4);
                ImGui::PopID();
            }
        }

        ImGui::Separator();
        ImGui::Spacing();

        // =================================================
        // ACCENT COLOR
        // =================================================

        ImGui::TextColored(
            menuAccent,
            "ACCENT COLOR"
        );

        ImGui::TextDisabled(
            "One color controls the whole interface"
        );

        ImGui::Spacing();

        if (ColorSquare(
            "Accent spectrum",
            &menuAccent
        )) {
            // Important: do not call ApplyDesign here.
            // It would replace the custom color with
            // the default accent of the selected theme.
            ApplyAccent(menuAccent);
        }

        ImGui::SameLine();

        ImGui::TextColored(
            menuAccent,
            "CUSTOM ACCENT"
        );

        ImGui::Spacing();

        // Quick color presets
        ImGui::TextDisabled("QUICK COLORS");

        ImVec4 presets[] = {
            ImVec4(0.10f, 0.90f, 0.48f, 1.0f),
            ImVec4(0.10f, 0.70f, 1.00f, 1.0f),
            ImVec4(0.72f, 0.30f, 1.00f, 1.0f),
            ImVec4(1.00f, 0.30f, 0.40f, 1.0f),
            ImVec4(1.00f, 0.65f, 0.15f, 1.0f),
            ImVec4(0.10f, 0.95f, 0.85f, 1.0f)
        };

        for (int i = 0; i < 6; i++) {
            ImGui::PushID(100 + i);

            if (i > 0) {
                ImGui::SameLine();
            }

            if (ImGui::ColorButton(
                "##preset",
                presets[i],
                ImGuiColorEditFlags_NoTooltip,
                ImVec2(29.0f, 27.0f)
            )) {
                ApplyAccent(presets[i]);
            }

            ImGui::PopID();
        }

        ImGui::Spacing();
        ImGui::Separator();
        ImGui::Spacing();

        // =================================================
        // ANIMATION ENGINE
        // =================================================

        ImGui::TextColored(
            menuAccent,
            "ANIMATION ENGINE"
        );

        ImGui::TextDisabled("MOTIF");

        ImGui::SameLine();

        ImGui::TextColored(
            Lighten(menuAccent, 0.20f),
            "%s",
            selectedDesign == kDesignNova
                ? "NETWORK + WAVE"
                : selectedDesign == kDesignCarbon
                    ? "SCANLINE SWEEP"
                    : selectedDesign == kDesignNebula
                        ? "NEBULA CLOUDS"
                        : "NEON REACTOR"
        );

        ImGui::Spacing();

        ImGui::TextDisabled(
            "NOVA UI / METAL EDITION"
        );

        ImGui::Spacing();
        ImGui::Separator();
        ImGui::Spacing();

        // =================================================
        // SYSTEM DIAGNOSTICS
        // =================================================

        ImGui::TextColored(
            menuAccent,
            "SYSTEM DIAGNOSTICS"
        );

        ImGui::TextDisabled(
            "Interface and rendering status"
        );

        ImGui::Spacing();

        if (ImGui::Button(
            diagnosticsExpanded
                ? "HIDE DIAGNOSTICS"
                : "SHOW DIAGNOSTICS",
            ImVec2(-1.0f, 32.0f)
        )) {
            diagnosticsExpanded = !diagnosticsExpanded;
        }

        if (diagnosticsExpanded) {
            ImGui::Spacing();

            if (ImGui::Button(
                "RUN UI CHECK",
                ImVec2(-1.0f, 35.0f)
            )) {
                diagnosticsExecuted = true;
            }

            ImGui::Spacing();

            ImGui::BeginChild(
                "DIAGNOSTICS_PANEL",
                ImVec2(0, 145.0f),
                true
            );

            bool viewReady = self.view != nil;
            bool deviceReady = self.device != nil;
            bool queueReady = self.queue != nil;

            StatusLine(
                "ImGui context",
                g_imgui && g_ctx != nullptr,
                "UI rendering context"
            );

            StatusLine(
                "Metal backend",
                g_metal,
                "ImGui Metal renderer"
            );

            StatusLine(
                "Metal device",
                deviceReady,
                "GPU device availability"
            );

            StatusLine(
                "Command queue",
                queueReady,
                "Metal command queue"
            );

            StatusLine(
                "Menu view",
                viewReady,
                "Overlay view availability"
            );

            ImGui::EndChild();

            ImGui::Spacing();

            if (diagnosticsExecuted) {
                ImGui::TextColored(
                    menuAccent,
                    "UI CHECK COMPLETED"
                );

                ImGui::TextDisabled(
                    "This check covers the menu renderer only."
                );
            }
            else {
                ImGui::TextDisabled(
                    "Press RUN UI CHECK to refresh status."
                );
            }
        }
    }

    ImGui::EndChild();

    ImGui::End();

    // =================================================
    // FOV DISPLAY
    // =================================================

    if (show_silent && show_fov) {
        ImDrawList *bg =
            ImGui::GetBackgroundDrawList();

        ImVec2 center(
            screenW * 0.5f,
            screenH * 0.5f
        );

        float pulse =
            0.5f + 0.5f * sinf(time * 2.0f);

        bg->AddCircle(
            center,
            fov_radius,
            ColorU32(
                fovColor,
                0.75f + pulse * 0.20f
            ),
            96,
            2.0f
        );

        bg->AddCircle(
            center,
            fov_radius + 3.0f + pulse * 2.0f,
            ColorU32(fovColor, 0.16f),
            96,
            1.0f
        );

        bg->AddCircleFilled(
            center,
            2.0f,
            ColorU32(fovColor)
        );
    }

    // =================================================
    // METAL RENDER
    // =================================================

    ImGui::Render();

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

    if (closePressed) {
        isMenuOpen = false;

        view.hidden = YES;
        view.paused = YES;
    }
}

// =====================================================
// SHOW / HIDE
// =====================================================

+ (void)showMenu:(id)sender {
    (void)sender;

    dispatch_async(
        dispatch_get_main_queue(),
        ^{
            UIWindow *window = nil;

            if (@available(iOS 13.0, *)) {
                for (
                    UIScene *scene in
                    UIApplication.sharedApplication.connectedScenes
                ) {
                    if (![scene isKindOfClass:[UIWindowScene class]]) {
                        continue;
                    }

                    UIWindowScene *windowScene =
                        (UIWindowScene *)scene;

                    for (
                        UIWindow *candidate in windowScene.windows
                    ) {
                        if (candidate.isKeyWindow) {
                            window = candidate;
                            break;
                        }
                    }

                    if (window) break;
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

            if (!window) return;

            if (!sharedMenu) {
                sharedMenu = [[Menu alloc] init];
            }

            if (
                !sharedMenu.device ||
                !sharedMenu.queue ||
                !sharedMenu.view ||
                !g_imgui ||
                !g_metal
            ) {
                return;
            }

            if (sharedMenu.view.superview != window) {
                [sharedMenu.view removeFromSuperview];

                sharedMenu.view.frame = window.bounds;

                sharedMenu.view.autoresizingMask =
                    UIViewAutoresizingFlexibleWidth |
                    UIViewAutoresizingFlexibleHeight;

                [window addSubview:sharedMenu.view];
            }

            isMenuOpen = !isMenuOpen;

            sharedMenu.view.hidden = !isMenuOpen;
            sharedMenu.mtk.paused = !isMenuOpen;

            if (isMenuOpen) {
                sharedMenu.mtk.frame = window.bounds;

                [window bringSubviewToFront:sharedMenu.view];

                if (g_ctx) {
                    ImGui::SetCurrentContext(g_ctx);

                    ImGuiIO& io = ImGui::GetIO();

                    io.MouseDown[0] = false;
                    io.MouseWheel = 0.0f;

                    g_pendingWheel.store(0.0f);
                    g_touchTracking = false;
                }
            }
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
