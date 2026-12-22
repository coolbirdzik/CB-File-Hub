// The part of the libmpv client and render API that VR mode uses.
// libmpv-2.dll is the copy media_kit already ships next to the app; it is
// loaded at run time, so the build needs neither its headers nor an import
// library. Values and layouts match mpv/client.h, render.h and render_gl.h
// (client API 2.x), which keep them stable.

#pragma once

#include <cstdint>

namespace mpv {

struct Handle;
struct RenderContext;

enum Format : int {
  kFormatNone = 0,
  kFormatString = 1,
  kFormatFlag = 3,
  kFormatInt64 = 4,
  kFormatDouble = 5,
};

enum EventId : int {
  kEventNone = 0,
  kEventShutdown = 1,
  kEventEndFile = 7,
  kEventFileLoaded = 8,
  kEventVideoReconfig = 17,
  kEventPlaybackRestart = 21,
  kEventPropertyChange = 22,
};

struct EventProperty {
  const char* name;
  int format;
  void* data;
};

enum EndFileReason : int {
  kEndEof = 0,
  kEndStop = 2,
  kEndQuit = 3,
  kEndError = 4,
  kEndRedirect = 5,
};

struct Event {
  int event_id;
  int error;
  uint64_t reply_userdata;
  void* data;
};

struct EventEndFile {
  int reason;
  int error;
  int64_t playlist_entry_id;
  int64_t playlist_insert_id;
  int playlist_insert_num_entries;
};

enum RenderParamType : int {
  kRenderParamInvalid = 0,
  kRenderParamApiType = 1,
  kRenderParamOpenGlInitParams = 2,
  kRenderParamOpenGlFbo = 3,
  kRenderParamFlipY = 4,
  kRenderParamBlockForTargetTime = 12,
};

constexpr uint64_t kRenderUpdateFrame = 1;

struct RenderParam {
  int type;
  void* data;
};

struct OpenGlInitParams {
  void* (*get_proc_address)(void* ctx, const char* name);
  void* get_proc_address_ctx;
};

struct OpenGlFbo {
  int fbo;
  int w;
  int h;
  int internal_format;
};

// Function table filled from libmpv-2.dll.
struct Api {
  Handle* (*create)();
  int (*initialize)(Handle*);
  void (*terminate_destroy)(Handle*);
  int (*set_option_string)(Handle*, const char*, const char*);
  int (*set_property_string)(Handle*, const char*, const char*);
  int (*get_property)(Handle*, const char*, int, void*);
  int (*observe_property)(Handle*, uint64_t, const char*, int);
  int (*command)(Handle*, const char**);
  int (*command_async)(Handle*, uint64_t, const char**);
  Event* (*wait_event)(Handle*, double);
  const char* (*error_string)(int);
  void (*free)(void*);
  int (*render_context_create)(RenderContext**, Handle*, RenderParam*);
  uint64_t (*render_context_update)(RenderContext*);
  int (*render_context_render)(RenderContext*, RenderParam*);
  void (*render_context_free)(RenderContext*);

  // Loads libmpv-2.dll from the directory of this executable.
  bool Load();
};

}  // namespace mpv
