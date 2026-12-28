"""Удаляет из диспетчера учётных данных пароли стенда: python forget.py <id сервера> ..."""
import ctypes, sys
cred = ctypes.WinDLL("advapi32").CredDeleteW
cred.argtypes = (ctypes.c_wchar_p, ctypes.c_uint32, ctypes.c_uint32)
print("паролей удалено:", sum(bool(cred(f"{i}.Flux FTP", 1, 0)) for i in sys.argv[1:]))
