#include <stddef.h>
#include <stdint.h>
#include <string.h>

                                                                              
                                                                             
                                                                            
                                                                               
                                                       
void *kine_heap_alloc(size_t size, size_t alignment);
void *kine_heap_realloc(void *pointer, size_t alignment, size_t size);
void kine_heap_free(void *pointer);

#define KINE_ALIGN 16u

void *__wrap_malloc(size_t size) {
    return kine_heap_alloc(size, KINE_ALIGN);
}

void __wrap_free(void *ptr) {
    kine_heap_free(ptr);
}

void *__wrap_calloc(size_t count, size_t size) {
    if (size && count > (size_t)-1 / size) return 0;
    void *ptr = kine_heap_alloc(count * size, KINE_ALIGN);
    if (ptr) memset(ptr, 0, count * size);
    return ptr;
}

void *__wrap_realloc(void *ptr, size_t size) {
    if (!ptr) return kine_heap_alloc(size, KINE_ALIGN);
    if (!size) { kine_heap_free(ptr); return 0; }
    return kine_heap_realloc(ptr, KINE_ALIGN, size);
}

int __wrap_posix_memalign(void **out, size_t alignment, size_t size) {
    if (alignment < sizeof(void *) || (alignment & (alignment - 1))) return 22;          
    *out = kine_heap_alloc(size, alignment < KINE_ALIGN ? KINE_ALIGN : alignment);
    return *out ? 0 : 12;          
}

                                                                          
                                               
void *__wrap_aligned_alloc(size_t alignment, size_t size) {
    return kine_heap_alloc(size, alignment < KINE_ALIGN ? KINE_ALIGN : alignment);
}

void *__wrap_memalign(size_t alignment, size_t size) {
    return __wrap_aligned_alloc(alignment, size);
}

int __wrap_clock(void) {
    static int ticks;
    return ++ticks;
}

int kine_luau_clock(void) {
    return __wrap_clock();
}

int __wrap_strcmp(const char *left, const char *right) {
    const unsigned char *a = (const unsigned char *)left;
    const unsigned char *b = (const unsigned char *)right;
    while (*a && *a == *b) { ++a; ++b; }
    return (int)*a - (int)*b;
}
