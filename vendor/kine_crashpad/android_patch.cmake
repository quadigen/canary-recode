                                                           
 
                                                                             
                                                                            
                                                                           
                                                                           
                                                                             
                                                           
                                                                    
                                                                            
                                                                            
                                            
 
                                                                           
                                                                            
                                                

function(kine_patch_file relative_path marker)
    set(_file "${CRASHPAD_SOURCE_DIR}/${relative_path}")
    if(NOT EXISTS "${_file}")
        message(FATAL_ERROR "Crashpad Android patch: ${_file} not found")
    endif()
    file(READ "${_file}" _source)
    string(FIND "${_source}" "${marker}" _already)
    if(NOT _already EQUAL -1)
        return()
    endif()
    math(EXPR _last "${ARGC} - 1")
    foreach(_index RANGE 2 ${_last} 2)
        math(EXPR _next "${_index} + 1")
        set(_original "${ARGV${_index}}")
        set(_patched "${ARGV${_next}}")
        string(FIND "${_source}" "${_original}" _position)
        if(_position EQUAL -1)
            message(FATAL_ERROR
                "Crashpad Android patch: ${_file} no longer matches; update "
                "vendor/kine_crashpad/android_patch.cmake for this Crashpad version")
        endif()
        string(REPLACE "${_original}" "${_patched}" _source "${_source}")
    endforeach()
    file(WRITE "${_file}" "${_source}")
    message(STATUS "Crashpad: patched ${relative_path} for Android")
endfunction()

set(_include_original [=[
                                   
                        
      
]=])
set(_include_patched [=[
                                   
                        
      

// KINE_ANDROID_PATCH
                         
                   
      
]=])

set(_store_original [=[
     
                          
]=])
set(_store_patched [=[
                           
      // One PEM file per trusted root. The Conscrypt APEX copy is updated
      // through Play system updates, so it is preferred when present.
      bool loaded_roots = false;
      for (const char* directory : {"/apex/com.android.conscrypt/cacerts",
                                    "/system/etc/security/cacerts"}) {
        DIR* listing = opendir(directory);
        if (!listing) {
          continue;
        }
        while (dirent* entry = readdir(listing)) {
          if (entry->d_name[0] == '.') {
            continue;
          }
          const std::string path =
              std::string(directory) + "/" + entry->d_name;
          if (SSL_CTX_load_verify_locations(
                  ctx_.get(), path.c_str(), nullptr) > 0) {
            loaded_roots = true;
          }
        }
        closedir(listing);
        if (loaded_roots) {
          break;
        }
      }
      if (!loaded_roots) {
        LOG(ERROR) << "no Android root certificates";
        return false;
      }
     
                          
]=])

kine_patch_file(util/net/http_transport_socket.cc KINE_ANDROID_PATCH
    "${_include_original}" "${_include_patched}"
    "${_store_original}" "${_store_patched}")

kine_patch_file(client/crashpad_client.h KINE_ANDROID_PATCH
    "#if BUILDFLAG(IS_WIN) || BUILDFLAG(IS_LINUX) || BUILDFLAG(IS_MAC) || DOXYGEN
  //! \\brief Adds a file to the list of files to be attached"
    "// KINE_ANDROID_PATCH: the attachment API is implemented for Android too.
#if BUILDFLAG(IS_WIN) || BUILDFLAG(IS_LINUX) || BUILDFLAG(IS_MAC) || \\
    BUILDFLAG(IS_ANDROID) || DOXYGEN
  //! \\brief Adds a file to the list of files to be attached")

kine_patch_file(client/crashpad_client_linux.cc KINE_ANDROID_PATCH
    "                              url,
                              annotations,
                              arguments);"
    "                              url,
                              /*http_proxy=*/\"\",  // KINE_ANDROID_PATCH
                              annotations,
                              arguments);"
    "base::FilePath(), database, metrics_dir, url, annotations, arguments);"
    "base::FilePath(), database, metrics_dir, url, \"\", annotations, arguments);")

                                                                        
                                                                       
                                                                           
kine_patch_file(handler/handler_main.cc KINE_ANDROID_PATCH
    "#if BUILDFLAG(IS_APPLE) || BUILDFLAG(IS_LINUX) || BUILDFLAG(IS_WIN)\n"
    "#if BUILDFLAG(IS_APPLE) || BUILDFLAG(IS_LINUX) || BUILDFLAG(IS_WIN) || \\\n    BUILDFLAG(IS_ANDROID)  // KINE_ANDROID_PATCH\n"
    "                                           options.url,
                                           options.annotations,"
    "                                           options.url,
                                           options.http_proxy,
                                           options.annotations,")

                                                                              
                                                                             
                                                                           
                                                                              
                                                                         
kine_patch_file(util/posix/spawn_subprocess.cc KINE_ANDROID_PATCH
    "#if BUILDFLAG(IS_ANDROID) && __ANDROID_API__ < 28\n"
    "// KINE_ANDROID_PATCH: fork() + execve() on every Android version.\n#if BUILDFLAG(IS_ANDROID)\n")
