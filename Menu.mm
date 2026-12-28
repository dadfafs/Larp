
#import <UIKit/UIKit.h>
#import <Metal/Metal.h>
#import <MetalKit/MetalKit.h>

#import "imgui.h"
#import "imgui_impl_metal.h"

#include <math.h>
#include <string.h>

// Внешнее состояние из Tweak.xm
extern struct EngineState {
    NSInteger status;
    BOOL initialized;
    BOOL setupCompleted;
    int attempted;
    int failed;
    char error[512];
} g_EngineState;

// Внутри @interface Menu () оставь свои свойства:
// device
// commandQueue

// Внутри @implementation Menu оставь свои переменные:
static bool show_wh = false;
static bool show_aim = false;
static bool show_silent = false;
static bool show_fov = true;
static float fov_radius = 50.0f;
static bool isMenuOpen = false;

// Внутри drawInMTKView: после ImGui::Begin(...)

ImDrawList* drawList = ImGui::GetWindowDrawList();
ImVec2 p = ImGui::GetWindowPos();
ImVec2 size = ImGui::GetWindowSize();
float time = ImGui::GetTime();

for (int i = 0; i < 3; i++) {
    float offset = time * 1.5f + i * 1.0f;

    ImVec2 prevPoint = ImVec2(
        p.x,
        p.y + size.y * 0.8f + sin(offset) * 15
    );

    for (float x = 0; x <= size.x; x += 5.0f) {
        float y = p.y + size.y * 0.8f
            + sin(x * 0.03f + offset) * 15
            + (i * 10);

        ImVec2 currentPoint = ImVec2(p.x + x, y);

        drawList->AddLine(
            prevPoint,
            currentPoint,
            IM_COL32(150, 50, 255, 80),
            2.0f
        );

        prevPoint = currentPoint;
    }
}

ImGui::Dummy(ImVec2(0, 5));
ImGui::Indent(10.0f);

ImGui::TextColored(purple, "Standoff 2 Private");
ImGui::Separator();

ImGui::Checkbox("Wallhack", &show_wh);
ImGui::Checkbox("Aimbot", &show_aim);

if (show_aim) {
    ImGui::Checkbox("Skeleton (Wallhack)", &show_wh);
    ImGui::Checkbox("Silent Aim", &show_silent);

    if (show_silent) {
        ImGui::SetNextItemWidth(110);

        ImGui::SliderFloat(
            "Radius",
            &fov_radius,
            10.0f,
            100.0f,
            "%.0f px"
        );

        ImGui::SliderFloat(
            "FOV Radius",
            &fov_radius,
            10.0f,
            200.0f,
            "%.0f px"
        );

        ImGui::Checkbox("Show FOV", &show_fov);
    }
}

// Читаем состояние из g_EngineState
BOOL initialized = g_EngineState.initialized;
BOOL setupCompleted = g_EngineState.setupCompleted;
int failed = g_EngineState.failed;

char errorBuf[512] = {0};

strncpy(
    errorBuf,
    g_EngineState.error,
    sizeof(errorBuf) - 1
);

// Окно с ошибкой
if (failed > 0) {
    ImGui::Separator();

    ImGui::TextColored(
        ImVec4(1.0f, 0.3f, 0.3f, 1.0f),
        "Hook errors: %d",
        failed
    );

    ImGui::TextWrapped(
        "%s",
        errorBuf[0]
            ? errorBuf
            : "Hook failed; details unavailable."
    );

    if (!setupCompleted) {
        ImGui::TextDisabled(
            "Hook setup still running..."
        );
    }
}

ImGui::Unindent(10.0f);

// Индикатор в меню
{
    ImVec2 pos = ImVec2(
        p.x + size.x - 20,
        p.y + 20
    );

    ImU32 color = initialized
        ? IM_COL32(0, 255, 0, 255)
        : IM_COL32(255, 0, 0, 255);

    drawList->AddCircleFilled(pos, 6.0f, color);
}

ImGui::End();

// FOV circle
if (show_aim && show_fov) {
    ImDrawList* bgDrawList = ImGui::GetBackgroundDrawList();

    ImVec2 center = ImVec2(
        io.DisplaySize.x / 2,
        io.DisplaySize.y / 2
    );

    bgDrawList->AddCircle(
        center,
        fov_radius,
        IM_COL32(153, 51, 255, 255),
        64,
        2.0f
    );
}

// SKELETON (ESP)
if (show_wh) {
    ImDrawList* bg = ImGui::GetBackgroundDrawList();

    // TODO: Здесь нужна логика чтения игроков и W2S.
    ImVec2 center = ImVec2(
        io.DisplaySize.x / 2,
        io.DisplaySize.y / 2
    );

    bg->AddCircleFilled(
        center,
        5.0f,
        IM_COL32(0, 255, 0, 255)
    );
}

// SILENT AIM
if (show_silent) {
    // TODO: Здесь оставлена исходная точка расширения.
    // Игровая логика не реализована.
}

ImGui::Render();

ImDrawData* drawData = ImGui::GetDrawData();

ImGui_ImplMetal_RenderDrawData(
    drawData,
    commandBuffer,
    renderEncoder
);
