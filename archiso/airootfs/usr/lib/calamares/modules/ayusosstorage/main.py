"""Check actual free space after mounting, including manual partitioning."""
import os

FREE_GIB = 16
GIB = 1024 ** 3


def run():
    import libcalamares

    root = libcalamares.globalstorage.value("rootMountPoint")
    if not root or root == "/" or not os.path.ismount(root):
        return ("AyusOS", "No se ha podido verificar el montaje de la partición raíz.")
    fs = os.statvfs(root)
    available = fs.f_bavail * fs.f_frsize
    if available < FREE_GIB * GIB:
        return ("Espacio insuficiente en la raíz (/)",
                f"Quedan {available / GIB:.2f} GiB libres. AyusOS necesita al menos "
                f"{FREE_GIB} GiB libres en /. Amplía la partición raíz antes de reintentar.")
    return None
