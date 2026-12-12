#import <UIKit/UIKit.h>
#import "Menu.h"

%hook UnityAppController
- (void)applicationDidBecomeActive:(UIApplication *)application {
    %orig;
    // Вызываем наше меню при запуске
    setupMenu();
}
%end
