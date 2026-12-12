#import <UIKit/UIKit.h>
#import "Menu.h"

// Вызов меню при старте
%hook UnityAppController
- (void)applicationDidBecomeActive:(UIApplication *)application {
    %orig;
    setupMenu();
}
%end

// Создание плавающей кнопки (Леона)
%hook UIWindow
- (void)makeKeyAndVisible {
    %orig;
    
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(3.0 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            
            // Создаем кнопку
            UIButton *button = [UIButton buttonWithType:UIButtonTypeCustom];
            button.frame = CGRectMake(20, 100, 60, 60); // Позиция и размер
            
            // Загружаем картинку Леона (файл должен называться icon.png и лежать в корне)
            UIImage *leonImage = [UIImage imageNamed:@"icon.png"];
            if (leonImage) {
                [button setImage:leonImage forState:UIControlStateNormal];
            } else {
                [button setTitle:@"L" forState:UIControlStateNormal]; // Заглушка, если картинки нет
                button.backgroundColor = [UIColor purpleColor];
            }
            
            // Делаем кнопку перетаскиваемой
            UIPanGestureRecognizer *pan = [[UIPanGestureRecognizer alloc] initWithTarget:button action:@selector(drag:)];
            [button addGestureRecognizer:pan];
            
            // Действие при нажатии (вызов меню)
            [button addTarget:[Menu class] action:@selector(showMenu:) forControlEvents:UIControlEventTouchUpInside];
            
            // Добавляем на экран
            [[UIApplication sharedApplication].keyWindow addSubview:button];
        });
    });
}
%end

// Метод для перетаскивания
%new
- (void)drag:(UIPanGestureRecognizer *)pan {
    CGPoint translation = [pan translationInView:pan.view.superview];
    pan.view.center = CGPointMake(pan.view.center.x + translation.x, pan.view.center.y + translation.y);
    [pan setTranslation:CGPointZero inView:pan.view.superview];
}
%end
