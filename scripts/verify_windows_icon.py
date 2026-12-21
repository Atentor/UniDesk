"""Compare the executable's icon resources with the original frames (no shell icon cache)."""
import ctypes
from ctypes import wintypes
from pathlib import Path
import struct
import sys


def verify(executable, ico):
    with executable.open("rb") as binary:
        binary.seek(0x3C)
        (pe_offset,) = struct.unpack("<I", binary.read(4))
        binary.seek(pe_offset)
        if binary.read(6) != b"PE\0\0\x64\x86":
            raise ValueError(f"Executável PE x64 esperado: {executable}")
    kernel = ctypes.WinDLL("kernel32", use_last_error=True)
    handle = ctypes.c_void_p
    for name, result, args in [
        ("LoadLibraryExW", handle, [wintypes.LPCWSTR, handle, wintypes.DWORD]),
        ("FindResourceW", handle, [handle, handle, handle]),
        ("LoadResource", handle, [handle, handle]),
        ("LockResource", handle, [handle]),
        ("SizeofResource", wintypes.DWORD, [handle, handle]),
        ("FreeLibrary", wintypes.BOOL, [handle]),
    ]:
        func = getattr(kernel, name)
        func.restype, func.argtypes = result, args

    # LOAD_LIBRARY_AS_DATAFILE | LOAD_LIBRARY_AS_IMAGE_RESOURCE, without executing the program.
    library = kernel.LoadLibraryExW(str(executable.resolve()), None, 0x22)
    if not library:
        raise ctypes.WinError(ctypes.get_last_error())

    def resource(kind, index):
        info = kernel.FindResourceW(library, index, kind)
        if not info:
            raise ctypes.WinError(ctypes.get_last_error())
        data = kernel.LockResource(kernel.LoadResource(library, info))
        size = kernel.SizeofResource(library, info)
        if not data or not size:
            raise ValueError(f"Recurso vazio: {kind}/{index}")
        return ctypes.string_at(data, size)

    try:
        group = resource(14, 101)
        expected = ico.read_bytes()
        if group[:6] != expected[:6]:
            raise ValueError("Cabeçalho do grupo de ícones divergente")
        count = struct.unpack_from("<H", expected, 4)[0]
        for index in range(count):
            entry = 6 + 16 * index
            packed = 6 + 14 * index
            # rc.exe fills in a single color plane when Pillow leaves it unspecified.
            ico_fields = list(struct.unpack_from("<BBBBHHI", expected, entry))
            group_fields = list(struct.unpack_from("<BBBBHHI", group, packed))
            if ico_fields[4] == 0 and group_fields[4] == 1:
                ico_fields[4] = 1
            if group_fields != ico_fields:
                raise ValueError(f"Metadados diferentes no quadro {index}")
            size, offset = struct.unpack_from("<II", expected, entry + 8)
            resource_id = struct.unpack_from("<H", group, packed + 12)[0]
            if resource(3, resource_id) != expected[offset:offset + size]:
                raise ValueError(f"Imagem diferente no quadro {index}")
        print(f"{executable.name}: {count} quadros do ICO confirmados no PE.")
    finally:
        kernel.FreeLibrary(library)


if __name__ == "__main__":
    verify(Path(sys.argv[1]), Path(sys.argv[2]))
