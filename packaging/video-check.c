/* Starts GStreamer inside Wine, as a game's first video would. The build's smoke test runs it
 * and then reads GStreamer's index to see which decoders it found. */
#include <windows.h>

typedef HRESULT (WINAPI *get_class_object)(const GUID *, const GUID *, void **);

int main(void)
{
    static const GUID wmv_decoder = {0x62ee5ddb,0x4f52,0x48e2,{0x89,0x28,0x78,0x7b,0x02,0x53,0xa0,0xbc}};
    static const GUID class_factory = {0x00000001,0,0,{0xc0,0,0,0,0,0,0,0x46}};
    HMODULE module = LoadLibraryA("winegstreamer.dll");
    get_class_object get = module ? (get_class_object)GetProcAddress(module, "DllGetClassObject") : NULL;
    void *factory;

    return get && SUCCEEDED(get(&wmv_decoder, &class_factory, &factory)) ? 0 : 1;
}
