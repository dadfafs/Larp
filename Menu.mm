#import "Menu.h"
#import "imgui.h"
#import "imgui_impl_metal.h"
// Импортируй сюда свои оффсеты и il2cpp, когда они понадобятся

static bool show_wh = false;
static bool show_aim = false;
static float fov_radius = 150.0f; // Радиус по умолчанию
static bool isMenuOpen = false;

@implementation Menu

void setupMenu() {
    // Инициализация ImGui и Metal (этот код обычно уже есть в шаблоне, мы его оставляем)
    // ...
}

// Метод, который вызывается при нажатии на иконку Леона
+ (void)showMenu:(id)sender {
    isMenuOpen = !isMenuOpen;
}

// Функция отрисовки (вызывается каждый кадр)
void RenderMenu() {
    if (isMenuOpen) {
        // --- НАСТРОЙКА ЦВЕТОВ (Черный фон, фиолетовая обводка) ---
        ImGuiStyle& style = ImGui::GetStyle();
        style.WindowRounding = 10.0f;
        style.FrameRounding = 5.0f;
        style.WindowBorderSize = 2.0f;
        
        // Фиолетовый цвет (R=0.6, G=0.2, B=1.0)
        ImVec4 purple = ImVec4(0.6f, 0.2f, 1.0f, 1.0f);
        ImVec4 black = ImVec4(0.05f, 0.05f, 0.05f, 0.95f);
        
        style.Colors[ImGuiCol_WindowBg] = black;
        style.Colors[ImGuiCol_Border] = purple;
        style.Colors[ImGuiCol_CheckMark] = purple;
        style.Colors[ImGuiCol_SliderGrab] = purple;
        style.Colors[ImGuiCol_SliderGrabActive] = ImVec4(0.7f, 0.3f, 1.0f, 1.0f);
        style.Colors[ImGuiCol_FrameBg] = ImVec4(0.1f, 0.1f, 0.1f, 1.0f);
        
        // --- ОКНО МЕНЮ ---
        ImGui::Begin("Drop Menu", nullptr, ImGuiWindowFlags_NoCollapse | ImGuiWindowFlags_AlwaysAutoResize);
        
        ImGui::TextColored(purple, "Standoff 2 Private");
        ImGui::Separator();
        
        ImGui::Checkbox("Wallhack", &show_wh);
        ImGui::Checkbox("Aimbot", &show_aim);
        
        if (show_aim) {
            ImGui::SliderFloat("FOV Radius", &fov_radius, 50.0f, 400.0f, "%.0f px");
        }
        
        ImGui::End();
    }

    // --- ОТРИСОВКА КРУГА FOV ---
    if (show_aim) {
        ImDrawList* drawList = ImGui::GetBackgroundDrawList();
        ImVec2 screenCenter = ImVec2(ImGui::GetIO().DisplaySize.x / 2, ImGui::GetIO().DisplaySize.y / 2);
        
        // Рисуем фиолетовый круг
        drawList->AddCircle(screenCenter, fov_radius, IM_COL32(153, 51, 255, 255), 64, 2.0f);
    }
}
@end
