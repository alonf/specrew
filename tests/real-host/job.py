"""A Windows job object. Every program that a program in the job starts is in the job too, and they end together, also when the driver dies."""
import _winapi
import ctypes
import datetime
import pathlib
import time
from ctypes import wintypes

LIMITS, PROCESS_IDS = 9, 3  # the two kinds of job information used here
END_ON_CLOSE = 0x2000
ASK_ABOUT = 0x1000  # the right to ask a process for its name and its start time, and nothing more
NO_HANDLE = wintypes.HANDLE(-1).value


class Limits(ctypes.Structure):
    _fields_ = [
        ("process_time", ctypes.c_int64), ("job_time", ctypes.c_int64), ("flags", wintypes.DWORD),
        ("smallest_set", ctypes.c_size_t), ("largest_set", ctypes.c_size_t), ("active", wintypes.DWORD),
        ("affinity", ctypes.c_size_t), ("priority", wintypes.DWORD), ("scheduling", wintypes.DWORD),
        ("counters", ctypes.c_uint64 * 6), ("memory", ctypes.c_size_t * 4),
    ]


class Entry(ctypes.Structure):
    _fields_ = [
        ("size", wintypes.DWORD), ("usage", wintypes.DWORD), ("pid", wintypes.DWORD), ("heap", ctypes.c_size_t),
        ("module", wintypes.DWORD), ("threads", wintypes.DWORD), ("parent", wintypes.DWORD), ("priority", wintypes.LONG),
        ("flags", wintypes.DWORD), ("name", wintypes.WCHAR * 260),
    ]


def declare(name, result, *arguments):
    function = getattr(ctypes.WinDLL("kernel32", use_last_error=True), name)
    function.restype, function.argtypes = result, arguments
    return function


H, D, B, P = wintypes.HANDLE, wintypes.DWORD, wintypes.BOOL, ctypes.c_void_p
create_job = declare("CreateJobObjectW", H, P, wintypes.LPCWSTR)
set_job = declare("SetInformationJobObject", B, H, ctypes.c_int, P, D)
ask_job = declare("QueryInformationJobObject", B, H, ctypes.c_int, P, D, P)
assign = declare("AssignProcessToJobObject", B, H, H)
is_in_job = declare("IsProcessInJob", B, H, H, P)
end_job = declare("TerminateJobObject", B, H, wintypes.UINT)
open_process = declare("OpenProcess", H, D, B, D)
close_handle = declare("CloseHandle", B, H)
process_times = declare("GetProcessTimes", B, H, P, P, P, P)
process_name = declare("QueryFullProcessImageNameW", B, H, D, wintypes.LPWSTR, P)
snapshot = declare("CreateToolhelp32Snapshot", H, D, D)
first_process = declare("Process32FirstW", B, H, P)
next_process = declare("Process32NextW", B, H, P)


def checked(value):
    if not value:
        raise ctypes.WinError(ctypes.get_last_error())
    return value


def started(handle):
    """The start time of a program, as Windows counts it."""
    times = (wintypes.FILETIME * 4)()
    size = ctypes.sizeof(wintypes.FILETIME)
    checked(process_times(handle, *(ctypes.byref(times, n * size) for n in range(4))))
    return times[0].dwHighDateTime << 32 | times[0].dwLowDateTime


def program(handle):
    name, length = ctypes.create_unicode_buffer(1024), D(1024)
    checked(process_name(handle, 0, name, ctypes.byref(length)))
    return pathlib.PureWindowsPath(name.value).name


class Job:
    def __init__(self):
        self._handle = checked(create_job(None, None))
        limits = Limits(flags=END_ON_CLOSE)
        checked(set_job(self._handle, LIMITS, ctypes.byref(limits), ctypes.sizeof(limits)))

    def add(self, handle, pid):
        """Puts a program that was just started in the job. Returns the names of the children it already had: those are outside."""
        if not assign(self._handle, int(handle)) and _winapi.WaitForSingleObject(int(handle), 0) != _winapi.WAIT_OBJECT_0:
            raise ctypes.WinError(ctypes.get_last_error())  # a program that has already ended is no error
        began = started(int(handle))
        outside = []
        view = snapshot(2, 0)
        if view == NO_HANDLE:
            raise ctypes.WinError(ctypes.get_last_error())
        try:
            entry = Entry(size=ctypes.sizeof(Entry))
            more = first_process(view, ctypes.byref(entry))
            while more:
                if entry.parent == pid and self._outside(entry.pid, began):
                    outside.append(entry.name)
                more = next_process(view, ctypes.byref(entry))
        finally:
            close_handle(view)
        return outside

    def _outside(self, pid, began):
        handle = open_process(ASK_ABOUT, False, pid)
        if not handle:  # it ended meanwhile
            return False
        try:
            inside = wintypes.BOOL()
            checked(is_in_job(handle, self._handle, ctypes.byref(inside)))
            # An older program can carry the number of an ended parent that this one got again.
            return not inside.value and started(handle) >= began
        finally:
            close_handle(handle)

    def running(self):
        """What runs in the job: program name and start time. No command lines: they hold profile paths."""
        room = 1024
        ids = (ctypes.c_size_t * (room + 1))()  # two 32-bit counts, then the numbers
        checked(ask_job(self._handle, PROCESS_IDS, ids, ctypes.sizeof(ids), None))
        found = []
        for pid in ids[1:1 + (ids[0] >> 32)]:
            handle = open_process(ASK_ABOUT, False, pid)
            if not handle:
                continue
            try:
                inside = wintypes.BOOL()
                if is_in_job(handle, self._handle, ctypes.byref(inside)) and inside.value:
                    found.append((started(handle), program(handle)))
            except OSError:  # it is ending
                continue
            finally:
                close_handle(handle)
        epoch = datetime.datetime(1601, 1, 1)
        return [
            {"program": name, "started": (epoch + datetime.timedelta(microseconds=began // 10)).isoformat(timespec="seconds") + "Z"}
            for began, name in sorted(found)
        ]

    def empty(self, seconds):
        """Waits until nothing runs in the job. Returns what still does when the time is over."""
        end = time.time() + seconds
        while (left := self.running()) and time.time() < end:
            time.sleep(0.1)
        return left

    def close(self, seconds=5):
        """Gives the programs a moment to end by themselves, then ends the rest. Returns what had to be ended. Safe to call twice."""
        if self._handle is None:
            return []
        left = self.empty(seconds)
        checked(end_job(self._handle, 1))
        self.empty(10)
        close_handle(self._handle)
        self._handle = None
        return left
