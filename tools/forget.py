"""Removes passwords of the test bench from the credential store: python forget.py <server id> ..."""
import ctypes, sys
cred = ctypes.WinDLL("advapi32").CredDeleteW
cred.argtypes = (ctypes.c_wchar_p, ctypes.c_uint32, ctypes.c_uint32)
print("passwords removed:", sum(bool(cred(f"{i}.Flux FTP", 1, 0)) for i in sys.argv[1:]))
