                                           
 
                                                                           
                                                                              
                                                                         
                                                                             
                                                                          
                                      
 
                                                                           
                                                               

set(_file "${CRASHPAD_SOURCE_DIR}/snapshot/win/process_snapshot_win.cc")
if(NOT EXISTS "${_file}")
    message(FATAL_ERROR "Crashpad privacy patch: ${_file} not found")
endif()
file(READ "${_file}" _source)

set(_marker "KINE_PRIVACY_PATCH")
string(FIND "${_source}" "${_marker}" _already)
if(NOT _already EQUAL -1)
    return()
endif()

set(_original [=[
  AddMemorySnapshotForUNICODE_STRING(
      process_parameters.CurrentDirectory.DosPath, &extra_memory_);
  AddMemorySnapshotForUNICODE_STRING(process_parameters.DllPath,
                                     &extra_memory_);
  AddMemorySnapshotForUNICODE_STRING(process_parameters.ImagePathName,
                                     &extra_memory_);
  AddMemorySnapshotForUNICODE_STRING(process_parameters.CommandLine,
                                     &extra_memory_);
  AddMemorySnapshotForUNICODE_STRING(process_parameters.WindowTitle,
                                     &extra_memory_);
  AddMemorySnapshotForUNICODE_STRING(process_parameters.DesktopInfo,
                                     &extra_memory_);
  AddMemorySnapshotForUNICODE_STRING(process_parameters.ShellInfo,
                                     &extra_memory_);
  AddMemorySnapshotForUNICODE_STRING(process_parameters.RuntimeData,
                                     &extra_memory_);
  AddMemorySnapshot(
      process_parameters.Environment,
      DetermineSizeOfEnvironmentBlock(process_parameters.Environment),
      &extra_memory_);
]=])

set(_replacement [=[
  // KINE_PRIVACY_PATCH: the environment block, command line, current
  // directory, window title and desktop/shell/runtime strings are not
  // captured; Kinemium uploads crash reports automatically.
  AddMemorySnapshotForUNICODE_STRING(process_parameters.DllPath,
                                     &extra_memory_);
  AddMemorySnapshotForUNICODE_STRING(process_parameters.ImagePathName,
                                     &extra_memory_);
]=])

string(FIND "${_source}" "${_original}" _position)
if(_position EQUAL -1)
    message(FATAL_ERROR
        "Crashpad privacy patch no longer matches ${_file}. Update "
        "vendor/kine_crashpad/privacy_patch.cmake for the new Crashpad version "
        "so environment variables stay out of Windows crash reports.")
endif()
string(REPLACE "${_original}" "${_replacement}" _source "${_source}")
file(WRITE "${_file}" "${_source}")
message(STATUS "Crashpad privacy patch applied to ${_file}")
