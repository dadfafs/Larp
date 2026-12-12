#import <UIKit/UIKit.h>
#import "Menu.h"

%hook UIWindow

- (void)makeKeyAndVisible {
    %orig;
    
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(3.0 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            
            UIButton *button = [UIButton buttonWithType:UIButtonTypeCustom];
            button.frame = CGRectMake(20, 100, 60, 60);
            
            // Ищем картинку сначала в бандле игры, а потом в системной папке Theos
            UIImage *leonImage = [UIImage imageNamed:@"icon.png"];
            if (!leonImage) {
                leonImage = [UIImage imageWithContentsOfFile:@"/Library/Application Support/333/icon.png"];
            }
            
            if (leonImage) {
                [button setImage:leonImage forState:UIControlStateNormal];
            } else {
                [button setTitle:@"L" forState:UIControlStateNormal];
                button.backgroundColor = [UIColor purpleColor];
            }
            
            UIPanGestureRecognizer *pan = [[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(drag:)];
            [button addGestureRecognizer:pan];
            
            [button addTarget:[Menu class] action:@selector(showMenu:) forControlEvents:UIControlEventTouchUpInside];
            
            [self addSubview:button];
            // Держим кнопку поверх всего
            [self bringSubviewToFront:button];
        });
    });
}

%new
- (void)drag:(UIPanGestureRecognizer *)pan {
    UIView *view = pan.view;
    CGPoint translation = [pan translationInView:view.superview];
    view.center = CGPointMake(view.center.x + translation.x, view.center.y + translation.y);
    [pan setTranslation:CGPointZero inView:view.superview];
    [view.superview bringSubviewToFront:view]; // При перетаскивании кнопка тоже остается сверху
}

%end
