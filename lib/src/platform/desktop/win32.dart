import 'dart:ffi';

// Never run: this package was developed without a Windows machine.

final _kernel32 = DynamicLibrary.open('kernel32.dll');

/// A job object that ends every process in it when this app is gone, however
/// it ended. Created once and never closed.
final Pointer<Void> _job = () {
  final job = _kernel32
      .lookupFunction<
        Pointer<Void> Function(Pointer<Void>, Pointer<Void>),
        Pointer<Void> Function(Pointer<Void>, Pointer<Void>)
      >('CreateJobObjectW')(nullptr, nullptr);
  // JOBOBJECT_EXTENDED_LIMIT_INFORMATION on 64-bit Windows: 144 bytes, with
  // LimitFlags at offset 16.
  const size = 144;
  final info = _kernel32
      .lookupFunction<
        Pointer<Void> Function(Uint32, IntPtr),
        Pointer<Void> Function(int, int)
      >('LocalAlloc')(0x40 /* LPTR: zeroed */, size);
  (info.cast<Uint8>() + 16).cast<Uint32>().value =
      0x2000; // JOB_OBJECT_LIMIT_KILL_ON_JOB_CLOSE
  _kernel32.lookupFunction<
    Int32 Function(Pointer<Void>, Int32, Pointer<Void>, Uint32),
    int Function(Pointer<Void>, int, Pointer<Void>, int)
  >('SetInformationJobObject')(job, 9, info, size);
  _kernel32.lookupFunction<
    Pointer<Void> Function(Pointer<Void>),
    Pointer<Void> Function(Pointer<Void>)
  >('LocalFree')(info);
  return job;
}();

/// Makes Windows end process [pid] together with this app.
bool endWithApp(int pid) {
  final process = _kernel32
      .lookupFunction<
        Pointer<Void> Function(Uint32, Int32, Uint32),
        Pointer<Void> Function(int, int, int)
      >('OpenProcess')(0x0101 /* SET_QUOTA | TERMINATE */, 0, pid);
  if (process == nullptr) return false;
  final assigned = _kernel32
      .lookupFunction<
        Int32 Function(Pointer<Void>, Pointer<Void>),
        int Function(Pointer<Void>, Pointer<Void>)
      >('AssignProcessToJobObject')(_job, process);
  _kernel32.lookupFunction<
    Int32 Function(Pointer<Void>),
    int Function(Pointer<Void>)
  >('CloseHandle')(process);
  return assigned != 0;
}

/// Whether this app runs as administrator.
bool isAdministrator() =>
    DynamicLibrary.open(
      'shell32.dll',
    ).lookupFunction<Int32 Function(), int Function()>('IsUserAnAdmin')() !=
    0;

/// Tells running programs that the proxy settings in the registry changed.
void refreshInternetSettings() {
  final setOption = DynamicLibrary.open('wininet.dll')
      .lookupFunction<
        Int32 Function(Pointer<Void>, Uint32, Pointer<Void>, Uint32),
        int Function(Pointer<Void>, int, Pointer<Void>, int)
      >('InternetSetOptionW');
  setOption(nullptr, 39 /* INTERNET_OPTION_SETTINGS_CHANGED */, nullptr, 0);
  setOption(nullptr, 37 /* INTERNET_OPTION_REFRESH */, nullptr, 0);
}
