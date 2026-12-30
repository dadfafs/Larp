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

enum {
    kThemePurple = 0,
    kThemeRed = 1,
    kThemeBlue = 2
};

static int selectedTheme = kThemePurple;
static ImVec4 menuAccent = ImVec4(0.66f, 0.34f, 1.00f, 1.00f);

static bool diagnosticsExecuted = false;
static bool diagnosticsExpanded = true;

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

// Metal textures retained for the lifetime of the menu.
static id<MTLTexture> g_redTexture = nil;
static id<MTLTexture> g_blueTexture = nil;
static id<MTLTexture> g_purpleTexture = nil;

static bool g_texturesAttempted = false;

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

static ImVec4 ThemeAccent(int theme) {
    switch (theme) {
        case kThemeRed:
            return ImVec4(1.00f, 0.22f, 0.36f, 1.00f);

        case kThemeBlue:
            return ImVec4(0.12f, 0.72f, 1.00f, 1.00f);

        default:
            return ImVec4(0.66f, 0.34f, 1.00f, 1.00f);
    }
}

// =====================================================
// THEME
// =====================================================

static void ApplyAccent(ImVec4 accent) {
    menuAccent = accent;

    ImGuiStyle& s = ImGui::GetStyle();

    s.Colors[ImGuiCol_Border] =
        ImVec4(accent.x, accent.y, accent.z, 0.42f);

    s.Colors[ImGuiCol_CheckMark] = accent;
    s.Colors[ImGuiCol_SliderGrab] = Darken(accent, 0.85f);
    s.Colors[ImGuiCol_SliderGrabActive] = Lighten(accent, 0.22f);

    s.Colors[ImGuiCol_Button] =
        ImVec4(
            accent.x * 0.25f,
            accent.y * 0.25f,
            accent.z * 0.25f,
            0.95f
        );

    s.Colors[ImGuiCol_ButtonHovered] =
        ImVec4(
            accent.x * 0.42f,
            accent.y * 0.42f,
            accent.z * 0.42f,
            1.0f
        );

    s.Colors[ImGuiCol_ButtonActive] = accent;
    s.Colors[ImGuiCol_Header] = Darken(accent, 0.30f);
    s.Colors[ImGuiCol_HeaderHovered] = Darken(accent, 0.48f);
    s.Colors[ImGuiCol_HeaderActive] = accent;

    s.Colors[ImGuiCol_Separator] =
        ImVec4(accent.x, accent.y, accent.z, 0.28f);

    s.Colors[ImGuiCol_FrameBg] =
        ImVec4(0.055f, 0.065f, 0.105f, 1.0f);

    s.Colors[ImGuiCol_FrameBgHovered] =
        ImVec4(0.085f, 0.095f, 0.15f, 1.0f);

    s.Colors[ImGuiCol_FrameBgActive] =
        ImVec4(0.11f, 0.12f, 0.19f, 1.0f);
}

static void ApplyTheme(int theme) {
    if (theme < kThemePurple || theme > kThemeBlue) {
        theme = kThemePurple;
    }

    selectedTheme = theme;

    ImGuiStyle& s = ImGui::GetStyle();

    s.WindowRounding = 19.0f;
    s.ChildRounding = 13.0f;
    s.FrameRounding = 8.0f;
    s.PopupRounding = 12.0f;
    s.GrabRounding = 8.0f;
    s.ScrollbarRounding = 8.0f;

    s.WindowBorderSize = 1.0f;
    s.ChildBorderSize = 1.0f;
    s.FrameBorderSize = 0.0f;

    s.WindowPadding = ImVec2(15.0f, 14.0f);
    s.FramePadding = ImVec2(10.0f, 8.0f);
    s.ItemSpacing = ImVec2(9.0f, 9.0f);
    s.ItemInnerSpacing = ImVec2(7.0f, 6.0f);

    s.ScrollbarSize = 4.0f;
    s.GrabMinSize = 14.0f;

    s.AntiAliasedLines = true;
    s.AntiAliasedFill = true;

    s.Colors[ImGuiCol_Text] =
        ImVec4(0.94f, 0.95f, 1.00f, 1.00f);

    s.Colors[ImGuiCol_TextDisabled] =
        ImVec4(0.48f, 0.51f, 0.62f, 1.00f);

    s.Colors[ImGuiCol_WindowBg] =
        ImVec4(0.018f, 0.020f, 0.040f, 0.985f);

    s.Colors[ImGuiCol_ChildBg] =
        ImVec4(0.035f, 0.038f, 0.070f, 0.94f);

    s.Colors[ImGuiCol_PopupBg] =
        ImVec4(0.035f, 0.038f, 0.070f, 0.99f);

    ApplyAccent(ThemeAccent(theme));
}

// =====================================================
// PEARL BASE64 TEXTURES
// =====================================================

// Red.txt, Blue.txt и Purple.txt вшиваются прямо в dylib во время компиляции,
// поэтому на устройстве никакие файлы не нужны.
// Все три .txt должны лежать рядом с Makefile (в корне проекта).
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

EMBED_FILE(nova_red_b64, "Red.txt")
EMBED_FILE(nova_blue_b64, "Blue.txt")
EMBED_FILE(nova_purple_b64, "Purple.txt")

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

    g_redTexture =
        LoadBase64Texture(
            device,
            @"Red.txt",
            nova_red_b64,
            nova_red_b64_end
        );

    g_blueTexture =
        LoadBase64Texture(
            device,
            @"Blue.txt",
            nova_blue_b64,
            nova_blue_b64_end
        );

    g_purpleTexture =
        LoadBase64Texture(
            device,
            @"Purple.txt",
            nova_purple_b64,
            nova_purple_b64_end
        );

    NSLog(
        @"[NOVA] Base64 textures: RED=%d BLUE=%d PURPLE=%d",
        g_redTexture != nil,
        g_blueTexture != nil,
        g_purpleTexture != nil
    );
}

static id<MTLTexture> CurrentPearlTexture(void) {
    switch (selectedTheme) {
        case kThemeRed:
            return g_redTexture;

        case kThemeBlue:
            return g_blueTexture;

        case kThemePurple:
        default:
            return g_purpleTexture;
    }
}

// =====================================================
// DRAW TEXTURE
// =====================================================

static void DrawTexture(
    ImDrawList *draw,
    id<MTLTexture> texture,
    ImVec2 a,
    ImVec2 b,
    float rounding,
    ImU32 tint
) {
    if (!draw || !texture) {
        return;
    }

    ImTextureID textureID =
        (ImTextureID)(__bridge void *)texture;

    draw->AddImageRounded(
        textureID,
        a,
        b,
        ImVec2(0.0f, 0.0f),
        ImVec2(1.0f, 1.0f),
        tint,
        rounding
    );
}

// =====================================================
// PEARL PANELS
// =====================================================

static void DrawPearlPanel(
    ImDrawList *draw,
    ImVec2 a,
    ImVec2 b,
    float rounding,
    ImVec4 accent,
    float opacity = 1.0f
) {
    if (!draw) {
        return;
    }

    draw->AddRectFilled(
        ImVec2(a.x - 2.0f, a.y - 2.0f),
        ImVec2(b.x + 2.0f, b.y + 2.0f),
        ColorU32(accent, 0.06f * opacity),
        rounding + 3.0f
    );

    // Use texture matching the selected theme.
    id<MTLTexture> pearl = CurrentPearlTexture();

    if (pearl) {
        DrawTexture(
            draw,
            pearl,
            a,
            b,
            rounding,
            IM_COL32(
                255,
                255,
                255,
                (int)(235.0f * opacity)
            )
        );

        draw->AddRectFilled(
            a,
            b,
            IM_COL32(8, 10, 25, 75),
            rounding
        );
    } else {
        draw->AddRectFilled(
            a,
            b,
            IM_COL32(15, 17, 36, 245),
            rounding
        );
    }

    draw->AddRect(
        a,
        b,
        ColorU32(accent, 0.55f * opacity),
        rounding,
        0,
        1.0f
    );

    draw->AddRect(
        ImVec2(a.x + 1.0f, a.y + 1.0f),
        ImVec2(b.x - 1.0f, b.y - 1.0f),
        IM_COL32(255, 255, 255, 22),
        rounding - 1.0f,
        0,
        1.0f
    );
}

static void DrawPearlHeader(
    ImDrawList *draw,
    ImVec2 pos,
    float width,
    float height,
    float time
) {
    if (!draw || width <= 0.0f) {
        return;
    }

    ImVec2 a(pos.x, pos.y);
    ImVec2 b(pos.x + width, pos.y + height);

    id<MTLTexture> headerTexture = CurrentPearlTexture();

    if (headerTexture) {
        DrawTexture(
            draw,
            headerTexture,
            a,
            b,
            12.0f,
            IM_COL32(255, 255, 255, 245)
        );

        draw->AddRectFilled(
            a,
            b,
            IM_COL32(8, 10, 25, 65),
            12.0f
        );
    } else {
        DrawPearlPanel(
            draw,
            a,
            b,
            12.0f,
            menuAccent
        );
    }

    float pulse = 0.65f + 0.35f * sinf(time * 1.8f);

    ImVec2 center(
        pos.x + width - 22.0f,
        pos.y + height * 0.5f
    );

    draw->AddCircleFilled(
        center,
        5.0f,
        ColorU32(menuAccent, 0.22f * pulse),
        32
    );

    draw->AddCircle(
        center,
        5.0f,
        ColorU32(Lighten(menuAccent, 0.35f), 0.85f),
        32,
        1.2f
    );

    draw->AddCircleFilled(
        ImVec2(center.x - 1.0f, center.y - 1.0f),
        1.5f,
        IM_COL32(255, 255, 255, 220)
    );
}

// =====================================================
// COLOR PICKER
// =====================================================

static bool ColorSquare(const char *id, ImVec4 *color) {
    if (!color) {
        return false;
    }

    ImVec4 before = *color;

    ImGui::PushID(id);

    if (ImGui::ColorButton(
        "##color_square",
        *color,
        ImGuiColorEditFlags_NoTooltip |
        ImGuiColorEditFlags_NoDragDrop,
        ImVec2(31.0f, 29.0f)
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

    return before.x != color->x ||
           before.y != color->y ||
           before.z != color->z ||
           before.w != color->w;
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

    ImGui::PushStyleVar(
        ImGuiStyleVar_FrameRounding,
        9.0f
    );

    if (active) {
        ImGui::PushStyleColor(
            ImGuiCol_Button,
            Darken(menuAccent, 0.55f)
        );

        ImGui::PushStyleColor(
            ImGuiCol_ButtonHovered,
            Darken(menuAccent, 0.42f)
        );

        ImGui::PushStyleColor(
            ImGuiCol_ButtonActive,
            menuAccent
        );
    } else {
        ImGui::PushStyleColor(
            ImGuiCol_Button,
            ImVec4(0.055f, 0.065f, 0.105f, 0.95f)
        );

        ImGui::PushStyleColor(
            ImGuiCol_ButtonHovered,
            ImVec4(0.10f, 0.11f, 0.17f, 1.0f)
        );

        ImGui::PushStyleColor(
            ImGuiCol_ButtonActive,
            Darken(menuAccent, 0.55f)
        );
    }

    ImGui::PushStyleColor(
        ImGuiCol_Text,
        ImVec4(0.96f, 0.97f, 1.0f, 1.0f)
    );

    if (ImGui::Button(label, ImVec2(width, 37.0f))) {
        selectedTab = index;
    }

    ImGui::PopStyleColor(4);
    ImGui::PopStyleVar();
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
    if (!enabled) {
        return;
    }

    float cardHeight = color ? 78.0f : 65.0f;

    ImGui::PushStyleVar(
        ImGuiStyleVar_ChildRounding,
        12.0f
    );

    ImGui::PushStyleColor(
        ImGuiCol_ChildBg,
        ImVec4(0, 0, 0, 0)
    );

    ImGui::BeginChild(
        title,
        ImVec2(0, cardHeight),
        false
    );

    ImVec2 p = ImGui::GetWindowPos();
    ImVec2 sz = ImGui::GetWindowSize();

    DrawPearlPanel(
        ImGui::GetWindowDrawList(),
        p,
        ImVec2(p.x + sz.x, p.y + sz.y),
        11.0f,
        menuAccent,
        0.9f
    );

    ImGui::SetCursorPos(ImVec2(12.0f, 9.0f));
    ImGui::Checkbox(title, enabled);

    if (color) {
        ImGui::SameLine();
        ImGui::SetCursorPosX(
            ImGui::GetWindowWidth() - 45.0f
        );
        ImGui::SetCursorPosY(8.0f);
        ColorSquare(title, color);
    }

    ImGui::SetCursorPosX(13.0f);
    ImGui::SetCursorPosY(45.0f);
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
        ImGui::GetWindowContentRegionMax().x - 83.0f
    );

    ImGui::TextColored(
        status
            ? ImVec4(0.30f, 0.90f, 0.62f, 1.0f)
            : ImVec4(1.0f, 0.35f, 0.42f, 1.0f),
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

        ApplyTheme(kThemePurple);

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

    io.MouseDown[0] = g_touchDown.load();
    io.MouseWheel = g_pendingWheel.exchange(0.0f);

    ImGui::NewFrame();

    float time = (float)ImGui::GetTime();

    float screenW = io.DisplaySize.x;
    float screenH = io.DisplaySize.y;

    bool closePressed = false;

    // =================================================
    // MENU WINDOW
    // =================================================

    if (isMenuOpen.load()) {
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
            "NOVA PEARL",
            nullptr,
            ImGuiWindowFlags_NoResize |
            ImGuiWindowFlags_NoCollapse |
            ImGuiWindowFlags_NoTitleBar |
            ImGuiWindowFlags_NoSavedSettings
        );

        ImDrawList *windowDraw =
            ImGui::GetWindowDrawList();

        ImVec2 windowPos =
            ImGui::GetWindowPos();

        ImVec2 windowSize =
            ImGui::GetWindowSize();

        DrawPearlHeader(
            windowDraw,
            ImVec2(
                windowPos.x + 11.0f,
                windowPos.y + 4.0f
            ),
            windowSize.x - 22.0f,
            42.0f,
            time
        );

        ImGui::TextColored(
            Lighten(menuAccent, 0.22f),
            "NOVA"
        );

        ImGui::SameLine();
        ImGui::TextDisabled("/ PEARL INTERFACE");

        ImGui::SameLine(
            ImGui::GetWindowContentRegionMax().x - 34.0f
        );

        closePressed = ImGui::Button(
            "X",
            ImVec2(27.0f, 25.0f)
        );

        ImGui::Spacing();
        ImGui::Separator();
        ImGui::Spacing();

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

        ImGui::BeginChild(
            "PEARL_CONTENT",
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
                "Visual feature configuration"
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
        }

        // =================================================
        // AIM
        // =================================================

        else if (selectedTab == 1) {
            SectionTitle(
                "AIM CONTROL",
                "Aim interface configuration"
            );

            {
                float cardHeight =
                    show_aimbot ? 150.0f : 76.0f;

                ImGui::BeginChild(
                    "AIMBOT_CARD",
                    ImVec2(0, cardHeight),
                    false
                );

                ImVec2 p = ImGui::GetWindowPos();
                ImVec2 sz = ImGui::GetWindowSize();

                DrawPearlPanel(
                    ImGui::GetWindowDrawList(),
                    p,
                    ImVec2(p.x + sz.x, p.y + sz.y),
                    12.0f,
                    menuAccent
                );

                ImGui::SetCursorPos(ImVec2(12, 10));

                ImGui::Checkbox(
                    "Aimbot",
                    &show_aimbot
                );

                ImGui::SetCursorPos(ImVec2(13, 43));

                ImGui::TextDisabled(
                    "Aimbot interface switch"
                );

                if (show_aimbot) {
                    ImGui::SetCursorPosY(72.0f);

                    ImGui::TextColored(
                        menuAccent,
                        "AIM RADIUS"
                    );

                    ImGui::SameLine();

                    ImGui::Text(
                        "%.0f px",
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
            }

            ImGui::Spacing();

            {
                float cardHeight =
                    show_silent ? 218.0f : 76.0f;

                ImGui::BeginChild(
                    "SILENT_CARD",
                    ImVec2(0, cardHeight),
                    false
                );

                ImVec2 p = ImGui::GetWindowPos();
                ImVec2 sz = ImGui::GetWindowSize();

                DrawPearlPanel(
                    ImGui::GetWindowDrawList(),
                    p,
                    ImVec2(p.x + sz.x, p.y + sz.y),
                    12.0f,
                    menuAccent
                );

                ImGui::SetCursorPos(ImVec2(12, 10));

                ImGui::Checkbox(
                    "Silent Aim",
                    &show_silent
                );

                ImGui::SetCursorPos(ImVec2(13, 43));

                ImGui::TextDisabled(
                    "Silent Aim interface switch"
                );

                if (show_silent) {
                    ImGui::SetCursorPosY(76.0f);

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
                        "FOV Radius: %.0f px",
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
            }
        }

        // =================================================
        // SETTINGS
        // =================================================

        else if (selectedTab == 2) {
            SectionTitle(
                "PERSONALIZATION",
                "Choose your pearl color"
            );

            ImGui::TextColored(
                menuAccent,
                "INTERFACE THEME"
            );

            ImGui::TextDisabled(
                "Select one of three pearl finishes"
            );

            ImGui::Spacing();

            const char *themeNames[] = {
                "PURPLE",
                "RED",
                "BLUE"
            };

            float spacing = 7.0f;

            float availableWidth =
                ImGui::GetContentRegionAvail().x;

            float themeWidth =
                (availableWidth - spacing * 2.0f) / 3.0f;

            for (int i = 0; i < 3; i++) {
                if (i > 0) {
                    ImGui::SameLine(0.0f, spacing);
                }

                ImVec4 accent = ThemeAccent(i);
                bool active = selectedTheme == i;

                ImGui::PushID(i);

                ImGui::PushStyleColor(
                    ImGuiCol_Button,
                    active
                        ? Darken(accent, 0.48f)
                        : ImVec4(0.045f, 0.050f, 0.085f, 1.0f)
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
                        : ImVec4(0.25f, 0.25f, 0.36f, 0.6f)
                );

                ImGui::PushStyleVar(
                    ImGuiStyleVar_FrameBorderSize,
                    active ? 1.2f : 0.6f
                );

                if (ImGui::Button(
                    themeNames[i],
                    ImVec2(themeWidth, 45.0f)
                )) {
                    ApplyTheme(i);
                }

                ImGui::PopStyleVar();
                ImGui::PopStyleColor(4);
                ImGui::PopID();
            }

            ImGui::Spacing();

            // IMAGE PREVIEW

            {
                ImVec2 p =
                    ImGui::GetCursorScreenPos();

                float w =
                    ImGui::GetContentRegionAvail().x;

                ImVec2 a(p.x, p.y);
                ImVec2 b(p.x + w, p.y + 58.0f);

                id<MTLTexture> previewTexture =
                    CurrentPearlTexture();

                if (previewTexture) {
                    DrawTexture(
                        ImGui::GetWindowDrawList(),
                        previewTexture,
                        a,
                        b,
                        10.0f,
                        IM_COL32(255, 255, 255, 235)
                    );

                    ImGui::GetWindowDrawList()->AddRectFilled(
                        a,
                        b,
                        IM_COL32(8, 10, 25, 95),
                        10.0f
                    );
                } else {
                    DrawPearlPanel(
                        ImGui::GetWindowDrawList(),
                        a,
                        b,
                        10.0f,
                        menuAccent
                    );
                }

                ImGui::SetCursorScreenPos(
                    ImVec2(
                        p.x + 12.0f,
                        p.y + 20.0f
                    )
                );

                ImGui::TextColored(
                    Lighten(menuAccent, 0.24f),
                    "PEARL FINISH ACTIVE"
                );

                ImGui::Dummy(ImVec2(w, 65.0f));
            }

            ImGui::Separator();
            ImGui::Spacing();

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
                ImVec2(-1.0f, 34.0f)
            )) {
                diagnosticsExpanded = !diagnosticsExpanded;
            }

            if (diagnosticsExpanded) {
                ImGui::Spacing();

                if (ImGui::Button(
                    "RUN UI CHECK",
                    ImVec2(-1.0f, 36.0f)
                )) {
                    diagnosticsExecuted = true;
                }

                ImGui::Spacing();

                ImGui::BeginChild(
                    "DIAGNOSTICS_PANEL",
                    ImVec2(0, 205.0f),
                    true
                );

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
                    self.device != nil,
                    "GPU device availability"
                );

                StatusLine(
                    "Command queue",
                    self.queue != nil,
                    "Metal command queue"
                );

                StatusLine(
                    "Menu view",
                    self.view != nil,
                    "Overlay view availability"
                );

                StatusLine(
                    "Red texture",
                    g_redTexture != nil,
                    "Red.txt"
                );

                StatusLine(
                    "Blue texture",
                    g_blueTexture != nil,
                    "Blue.txt"
                );

                StatusLine(
                    "Purple texture",
                    g_purpleTexture != nil,
                    "Purple.txt"
                );

                ImGui::EndChild();

                ImGui::Spacing();

                if (diagnosticsExecuted) {
                    ImGui::TextColored(
                        menuAccent,
                        "UI CHECK COMPLETED"
                    );

                    ImGui::TextDisabled(
                        "Renderer and resource check completed."
                    );
                } else {
                    ImGui::TextDisabled(
                        "Press RUN UI CHECK to refresh status."
                    );
                }
            }
        }

        ImGui::EndChild();
        ImGui::End();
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

        float pulse =
            0.5f + 0.5f * sinf(time * 2.0f);

        bg->AddCircle(
            center,
            fov_radius,
            ColorU32(
                fovColor,
                0.78f + pulse * 0.18f
            ),
            96,
            2.0f
        );

        bg->AddCircle(
            center,
            fov_radius + 3.0f + pulse * 2.0f,
            ColorU32(fovColor, 0.14f),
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

    // =================================================
    // CLOSE MENU
    // =================================================

    if (closePressed) {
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
                NSLog(@"[NOVA] No active window");
                return;
            }

            if (!sharedMenu) {
                sharedMenu = [[Menu alloc] init];
            }

            if (!sharedMenu.device ||
                !sharedMenu.queue ||
                !g_imgui ||
                !g_metal) {

                NSLog(@"[NOVA] Menu initialization failed");
                return;
            }

            UIView *menuView = sharedMenu.view;

            if (!menuView ||
                ![menuView isKindOfClass:[MTKView class]]) {

                NSLog(@"[NOVA] Metal view unavailable");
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

            bool newState = !isMenuOpen.load();

            isMenuOpen.store(newState);

            sharedMenu.mtk.frame = window.bounds;

            if (newState) {
                [window bringSubviewToFront:menuView];

                g_touchDown.store(false);
                g_pendingWheel.store(0.0f);
                g_touchTracking = false;
            }

            UpdateOverlayVisibility(sharedMenu);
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
