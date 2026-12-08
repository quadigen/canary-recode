                                                        
#include <stddef.h>
#include <stdint.h>
#include <stdlib.h>

                                                                           
                                                                      
uint32_t SDL_GetWindowID(void *window) { (void)window; return 0; }
void *SDL_GetWindowFromID(uint32_t id) { (void)id; return NULL; }
uint32_t SDL_GetDisplayForWindow(void *window) { (void)window; return 0; }
const void *SDL_GetCurrentDisplayMode(uint32_t display) { (void)display; return NULL; }

                                                                         
                                                                    
__attribute__((export_name("kine_web_gl_alloc"))) void *kine_web_gl_alloc(size_t size) { return malloc(size); }
__attribute__((export_name("kine_web_gl_free"))) void kine_web_gl_free(void *pointer) { free(pointer); }

                                                                             
                                                                             
                                                                   
void *__libc_malloc(size_t size) { return malloc(size); }
void *__libc_calloc(size_t count, size_t size) { return calloc(count, size); }
void __libc_free(void *pointer) { free(pointer); }
void *emscripten_builtin_malloc(size_t size) { return malloc(size); }
void emscripten_builtin_free(void *pointer) { free(pointer); }
void *emscripten_builtin_memalign(size_t alignment, size_t size) {
	void *pointer = NULL;
	return posix_memalign(&pointer, alignment < sizeof(void *) ? sizeof(void *) : alignment, size) == 0 ? pointer : NULL;
}
