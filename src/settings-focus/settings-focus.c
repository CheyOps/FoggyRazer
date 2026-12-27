/* System Settings puts the cursor in its search box when it starts, and that opens the on-screen keyboard. KDE means to
 * skip this when the keyboard would open (Kirigami's InputMethod.willShowOnActive), but the box is made before KWin's
 * answer arrives. Loaded into System Settings only (/usr/local/bin/systemsettings), this answers "yes" from the start. */
#include <stdlib.h>
__attribute__((constructor)) static void once(void) { unsetenv("LD_PRELOAD"); }    /* not for programs it starts */
_Bool answer(const void *self) __asm__("_ZNK8Kirigami8Platform11InputMethod16willShowOnActiveEv");
_Bool answer(const void *self) { (void)self; return 1; }
