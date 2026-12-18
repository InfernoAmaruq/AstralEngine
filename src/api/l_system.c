#include "api.h"
#include "system/system.h"
#include "data/image.h"
#include "core/os.h"
#include "util.h"
#include <string.h>

StringEntry lovrCursorType[] = {
    [OS_ARROW_CURSOR] = ENTRY("default"),
    [OS_HAND_CURSOR] = ENTRY("hand"),
    [OS_CROSSHAIR_CURSOR] = ENTRY("crosshair"),
    [OS_IBEAM_CURSOR] = ENTRY("ibeam"),
    [OS_HRESIZE_CURSOR] = ENTRY("hresize"),
    [OS_VRESIZE_CURSOR] = ENTRY("vresize"),
    {0}
};

StringEntry lovrKeyboardKey[] = {
  [OS_KEY_A] = ENTRY("a"),
  [OS_KEY_B] = ENTRY("b"),
  [OS_KEY_C] = ENTRY("c"),
  [OS_KEY_D] = ENTRY("d"),
  [OS_KEY_E] = ENTRY("e"),
  [OS_KEY_F] = ENTRY("f"),
  [OS_KEY_G] = ENTRY("g"),
  [OS_KEY_H] = ENTRY("h"),
  [OS_KEY_I] = ENTRY("i"),
  [OS_KEY_J] = ENTRY("j"),
  [OS_KEY_K] = ENTRY("k"),
  [OS_KEY_L] = ENTRY("l"),
  [OS_KEY_M] = ENTRY("m"),
  [OS_KEY_N] = ENTRY("n"),
  [OS_KEY_O] = ENTRY("o"),
  [OS_KEY_P] = ENTRY("p"),
  [OS_KEY_Q] = ENTRY("q"),
  [OS_KEY_R] = ENTRY("r"),
  [OS_KEY_S] = ENTRY("s"),
  [OS_KEY_T] = ENTRY("t"),
  [OS_KEY_U] = ENTRY("u"),
  [OS_KEY_V] = ENTRY("v"),
  [OS_KEY_W] = ENTRY("w"),
  [OS_KEY_X] = ENTRY("x"),
  [OS_KEY_Y] = ENTRY("y"),
  [OS_KEY_Z] = ENTRY("z"),
  [OS_KEY_0] = ENTRY("0"),
  [OS_KEY_1] = ENTRY("1"),
  [OS_KEY_2] = ENTRY("2"),
  [OS_KEY_3] = ENTRY("3"),
  [OS_KEY_4] = ENTRY("4"),
  [OS_KEY_5] = ENTRY("5"),
  [OS_KEY_6] = ENTRY("6"),
  [OS_KEY_7] = ENTRY("7"),
  [OS_KEY_8] = ENTRY("8"),
  [OS_KEY_9] = ENTRY("9"),
  [OS_KEY_SPACE] = ENTRY("space"),
  [OS_KEY_ENTER] = ENTRY("return"),
  [OS_KEY_TAB] = ENTRY("tab"),
  [OS_KEY_ESCAPE] = ENTRY("escape"),
  [OS_KEY_BACKSPACE] = ENTRY("backspace"),
  [OS_KEY_UP] = ENTRY("up"),
  [OS_KEY_DOWN] = ENTRY("down"),
  [OS_KEY_LEFT] = ENTRY("left"),
  [OS_KEY_RIGHT] = ENTRY("right"),
  [OS_KEY_HOME] = ENTRY("home"),
  [OS_KEY_END] = ENTRY("end"),
  [OS_KEY_PAGE_UP] = ENTRY("pageup"),
  [OS_KEY_PAGE_DOWN] = ENTRY("pagedown"),
  [OS_KEY_INSERT] = ENTRY("insert"),
  [OS_KEY_DELETE] = ENTRY("delete"),
  [OS_KEY_F1] = ENTRY("f1"),
  [OS_KEY_F2] = ENTRY("f2"),
  [OS_KEY_F3] = ENTRY("f3"),
  [OS_KEY_F4] = ENTRY("f4"),
  [OS_KEY_F5] = ENTRY("f5"),
  [OS_KEY_F6] = ENTRY("f6"),
  [OS_KEY_F7] = ENTRY("f7"),
  [OS_KEY_F8] = ENTRY("f8"),
  [OS_KEY_F9] = ENTRY("f9"),
  [OS_KEY_F10] = ENTRY("f10"),
  [OS_KEY_F11] = ENTRY("f11"),
  [OS_KEY_F12] = ENTRY("f12"),
  [OS_KEY_BACKTICK] = ENTRY("`"),
  [OS_KEY_MINUS] = ENTRY("-"),
  [OS_KEY_EQUALS] = ENTRY("="),
  [OS_KEY_LEFT_BRACKET] = ENTRY("["),
  [OS_KEY_RIGHT_BRACKET] = ENTRY("]"),
  [OS_KEY_BACKSLASH] = ENTRY("\\"),
  [OS_KEY_SEMICOLON] = ENTRY(";"),
  [OS_KEY_APOSTROPHE] = ENTRY("'"),
  [OS_KEY_COMMA] = ENTRY(","),
  [OS_KEY_PERIOD] = ENTRY("."),
  [OS_KEY_SLASH] = ENTRY("/"),
  [OS_KEY_KP_0] = ENTRY("kp0"),
  [OS_KEY_KP_1] = ENTRY("kp1"),
  [OS_KEY_KP_2] = ENTRY("kp2"),
  [OS_KEY_KP_3] = ENTRY("kp3"),
  [OS_KEY_KP_4] = ENTRY("kp4"),
  [OS_KEY_KP_5] = ENTRY("kp5"),
  [OS_KEY_KP_6] = ENTRY("kp6"),
  [OS_KEY_KP_7] = ENTRY("kp7"),
  [OS_KEY_KP_8] = ENTRY("kp8"),
  [OS_KEY_KP_9] = ENTRY("kp9"),
  [OS_KEY_KP_DECIMAL] = ENTRY("kp."),
  [OS_KEY_KP_DIVIDE] = ENTRY("kp/"),
  [OS_KEY_KP_MULTIPLY] = ENTRY("kp*"),
  [OS_KEY_KP_SUBTRACT] = ENTRY("kp-"),
  [OS_KEY_KP_ADD] = ENTRY("kp+"),
  [OS_KEY_KP_ENTER] = ENTRY("kpenter"),
  [OS_KEY_KP_EQUALS] = ENTRY("kp="),
  [OS_KEY_LEFT_CONTROL] = ENTRY("lctrl"),
  [OS_KEY_LEFT_SHIFT] = ENTRY("lshift"),
  [OS_KEY_LEFT_ALT] = ENTRY("lalt"),
  [OS_KEY_LEFT_OS] = ENTRY("lgui"),
  [OS_KEY_RIGHT_CONTROL] = ENTRY("rctrl"),
  [OS_KEY_RIGHT_SHIFT] = ENTRY("rshift"),
  [OS_KEY_RIGHT_ALT] = ENTRY("ralt"),
  [OS_KEY_RIGHT_OS] = ENTRY("rgui"),
  [OS_KEY_CAPS_LOCK] = ENTRY("capslock"),
  [OS_KEY_SCROLL_LOCK] = ENTRY("scrolllock"),
  [OS_KEY_NUM_LOCK] = ENTRY("numlock"),
  { 0 }
};

#ifdef LOVR_ENABLE_CONTROLLER
StringEntry lovrGamepadButton[] = {
  [OS_GP_BUTTON_A] = ENTRY("a"),
  [OS_GP_BUTTON_B] = ENTRY("b"),
  [OS_GP_BUTTON_X] = ENTRY("x"),
  [OS_GP_BUTTON_Y] = ENTRY("y"),

  [OS_GP_BUTTON_LEFT_BUMPER] = ENTRY("leftbumper"),
  [OS_GP_BUTTON_RIGHT_BUMPER] = ENTRY("rightbumper"),

  [OS_GP_BUTTON_BACK] = ENTRY("back"),
  [OS_GP_BUTTON_START] = ENTRY("start"),
  [OS_GP_BUTTON_GUIDE] = ENTRY("guide"),

  [OS_GP_BUTTON_LEFT_THUMB] = ENTRY("leftthumb"),
  [OS_GP_BUTTON_RIGHT_THUMB] = ENTRY("rightthumb"),

  [OS_GP_BUTTON_DPAD_UP] = ENTRY("up"),
  [OS_GP_BUTTON_DPAD_RIGHT] = ENTRY("right"),
  [OS_GP_BUTTON_DPAD_DOWN] = ENTRY("down"),
  [OS_GP_BUTTON_DPAD_LEFT] = ENTRY("left"),

  { 0 }
};

StringEntry lovrGamepadAxis[] = {
  [OS_AXIS_LEFT] = ENTRY("axisleft"),
  [OS_AXIS_RIGHT] = ENTRY("axisright"),

  [OS_AXIS_LEFT_TRIGGER] = ENTRY("triggerleft"),
  [OS_AXIS_RIGHT_TRIGGER] = ENTRY("triggerright"),
  { 0 }
};
#endif

StringEntry lovrPermission[] = {
  [PERMISSION_AUDIO_CAPTURE] = ENTRY("audiocapture"),
  [PERMISSION_HAND_TRACKING] = ENTRY("handtracking"),
  [PERMISSION_EYE_TRACKING] = ENTRY("eyetracking"),
  [PERMISSION_BODY_TRACKING] = ENTRY("bodytracking"),
  [PERMISSION_ANCHOR_TRACKING] = ENTRY("anchortracking"),
  { 0 }
};

static int l_lovrSystemGetOS(lua_State* L) {
  lua_pushstring(L, lovrSystemGetOS());
  return 1;
}

static int l_lovrSystemGetCoreCount(lua_State* L) {
  lua_pushinteger(L, lovrSystemGetCoreCount());
  return 1;
}

static int l_lovrSystemOpenConsole(lua_State* L) {
  lovrSystemOpenConsole();
  return 0;
}

static int l_lovrSystemHasPermission(lua_State* L) {
  Permission permission = luax_checkenum(L, 1, Permission, NULL);
  PermissionStatus status = lovrSystemGetPermissionStatus(permission);
  lua_pushboolean(L, status == PERMISSION_GRANTED);
  return 1;
}

static bool luax_pollpermission(void** context, bool* ready) {
  *ready = lovrSystemGetPermissionStatus((Permission) (uintptr_t) *context) != PERMISSION_PENDING;
  return true;
}

static bool luax_waitpermission(void** context) {
  while (lovrSystemGetPermissionStatus((Permission) (uintptr_t) *context) == PERMISSION_PENDING) {
    os_sleep(.001);
  }
  return true;
}

static int luax_pushpermission(lua_State* L, bool success, void* context) {
  lua_pushboolean(L, lovrSystemGetPermissionStatus((Permission) (uintptr_t) context) == PERMISSION_GRANTED);
  return 1;
}

static int l_lovrSystemRequestPermission(lua_State* L) {
  Permission permission = luax_checkenum(L, 1, Permission, NULL);
  if (!luax_getthreaddata(L)) {
    lovrSystemRequestPermission(permission);
    return 0;
  } else if (lovrSystemRequestPermission(permission)) {
    return luax_yieldpoll(L, luax_pollpermission, luax_waitpermission, luax_pushpermission, (void*) (uintptr_t) permission);
  } else {
    lua_pushboolean(L, true);
    return 1;
  }
}

static int l_lovrSystemOpenWindow(lua_State* L) {
  os_window_config window;
  memset(&window, 0, sizeof(window));

  luaL_checktype(L, 1, LUA_TTABLE);

  lua_getfield(L, 1, "width");
  window.width = luaL_optinteger(L, -1, 1280);
  lua_pop(L, 1);

  lua_getfield(L, 1, "height");
  window.height = luaL_optinteger(L, -1, 800);
  lua_pop(L, 1);

  lua_getfield(L, 1, "centered");
  window.centered = lua_toboolean(L, -1);
  lua_pop(L, 1);

  lua_getfield(L, 1, "fullscreen");
  window.fullscreen = lua_toboolean(L, -1);
  lua_pop(L, 1);

  lua_getfield(L, 1, "resizable");
  window.resizable = lua_toboolean(L, -1);
  lua_pop(L, 1);

  lua_getfield(L, 1, "title");
  window.title = luaL_optstring(L, -1, "LÖVR");
  lua_pop(L, 1);

  lua_getfield(L, 1, "icon");
  Image* image = NULL;
  if (!lua_isnil(L, -1)) {
    image = luax_checkimage(L, -1);
    window.icon.data = lovrImageGetLayerData(image, 0, 0);
    window.icon.width = lovrImageGetWidth(image, 0);
    window.icon.height = lovrImageGetHeight(image, 0);
  }
  lua_pop(L, 1);

  // Deprecated method for setting fullscreen
  if (window.width == 0 || window.height == 0) {
    window.fullscreen = true;
    window.width = 1280;
    window.height = 800;
  }

  bool success = lovrSystemOpenWindow(&window);
  lovrRelease(image, lovrImageDestroy);
  luax_assert(L, success);
  return 0;
}

static int l_lovrSystemIsWindowOpen(lua_State* L) {
  bool open = lovrSystemIsWindowOpen();
  lua_pushboolean(L, open);
  return 1;
}

static int l_lovrSystemIsWindowVisible(lua_State* L) {
  bool visible = lovrSystemIsWindowVisible();
  lua_pushboolean(L, visible);
  return 1;
}

static int l_lovrSystemIsWindowFocused(lua_State* L) {
  bool focused = lovrSystemIsWindowFocused();
  lua_pushboolean(L, focused);
  return 1;
}

static int l_lovrSystemIsWindowFullscreen(lua_State* L) {
  bool fullscreen = lovrSystemIsWindowFullscreen();
  lua_pushboolean(L, fullscreen);
  return 1;
}

static int l_lovrSystemSetWindowFullscreen(lua_State* L) {
  bool fullscreen = lua_toboolean(L, 1);
  lovrSystemSetWindowFullscreen(fullscreen);
  return 0;
}

static int l_lovrSystemGetWindowWidth(lua_State* L) {
  uint32_t width, height;
  lovrSystemGetWindowSize(&width, &height);
  lua_pushnumber(L, width);
  return 1;
}

static int l_lovrSystemGetWindowHeight(lua_State* L) {
  uint32_t width, height;
  lovrSystemGetWindowSize(&width, &height);
  lua_pushnumber(L, height);
  return 1;
}

static int l_lovrSystemGetWindowDimensions(lua_State* L) {
  uint32_t width, height;
  lovrSystemGetWindowSize(&width, &height);
  lua_pushnumber(L, width);
  lua_pushnumber(L, height);
  return 2;
}

static int l_lovrSystemSetWindowSize(lua_State* L)
{
    lua_Number h,w;
    h = lua_tonumber(L,1);
    w = lua_tonumber(L,2);

    lovrSystemSetWindowSize(h,w);

    return 0;
}

static int l_lovrSystemGetWindowDensity(lua_State* L) {
  lua_pushnumber(L, lovrSystemGetWindowDensity());
  return 1;
}

static int l_lovrSystemPollEvents(lua_State* L) {
  double timeout = luaL_optnumber(L, 1, 0.);
  lovrSystemPollEvents(timeout);
  return 0;
}

static int l_lovrSystemIsKeyDown(lua_State* L) {
  int count = lua_gettop(L);
  for (int i = 0; i < count; i++) {
    os_key key = luax_checkenum(L, i + 1, KeyboardKey, NULL);
    if (lovrSystemIsKeyDown(key)) {
      lua_pushboolean(L, true);
      return 1;
    }
  }
  lua_pushboolean(L, false);
  return 1;
}

static int l_lovrSystemWasKeyPressed(lua_State* L) {
  int count = lua_gettop(L);
  for (int i = 0; i < count; i++) {
    os_key key = luax_checkenum(L, i + 1, KeyboardKey, NULL);
    if (lovrSystemWasKeyPressed(key)) {
      lua_pushboolean(L, true);
      return 1;
    }
  }
  lua_pushboolean(L, false);
  return 1;
}

static int l_lovrSystemWasKeyReleased(lua_State* L) {
  int count = lua_gettop(L);
  for (int i = 0; i < count; i++) {
    os_key key = luax_checkenum(L, i + 1, KeyboardKey, NULL);
    if (lovrSystemWasKeyReleased(key)) {
      lua_pushboolean(L, true);
      return 1;
    }
  }
  lua_pushboolean(L, false);
  return 1;
}

static int l_lovrSystemHasKeyRepeat(lua_State* L) {
  lua_pushboolean(L, lovrSystemHasKeyRepeat());
  return 1;
}

static int l_lovrSystemSetKeyRepeat(lua_State* L) {
  bool repeat = lua_toboolean(L, 1);
  lovrSystemSetKeyRepeat(repeat);
  return 0;
}

static int l_lovrSystemGetMouseX(lua_State* L) {
  double x, y;
  lovrSystemGetMousePosition(&x, &y);
  lua_pushnumber(L, x);
  return 1;
}

static int l_lovrSystemGetMouseY(lua_State* L) {
  double x, y;
  lovrSystemGetMousePosition(&x, &y);
  lua_pushnumber(L, y);
  return 1;
}

static int l_lovrSystemGetMousePosition(lua_State* L) {
  double x, y;
  lovrSystemGetMousePosition(&x, &y);
  lua_pushnumber(L, x);
  lua_pushnumber(L, y);
  return 2;
}

static int l_lovrSystemIsMouseDown(lua_State* L) {
  int button = luaL_checkinteger(L, 1) - 1;
  bool down = lovrSystemIsMouseDown(button);
  lua_pushboolean(L, down);
  return 1;
}

static int l_lovrSystemWasMousePressed(lua_State* L) {
  int button = luaL_checkinteger(L, 1) - 1;
  bool pressed = lovrSystemWasMousePressed(button);
  lua_pushboolean(L, pressed);
  return 1;
}

static int l_lovrSystemWasMouseReleased(lua_State* L) {
  int button = luaL_checkinteger(L, 1) - 1;
  bool released = lovrSystemWasMouseReleased(button);
  lua_pushboolean(L, released);
  return 1;
}

static int l_lovrSystemIsMouseGrabbed(lua_State* L) {
  bool grabbed = lovrSystemIsMouseGrabbed();
  lua_pushboolean(L, grabbed);
  return 1;
}

static int l_lovrSystemSetMouseGrabbed(lua_State* L) {
  bool grabbed = lua_toboolean(L, 1);
  lovrSystemSetMouseGrabbed(grabbed);
  return 0;
}

static int l_lovrSystemGetClipboardText(lua_State* L) {
  const char* text = lovrSystemGetClipboardText();
  lua_pushstring(L, text);
  return 1;
}

static int l_lovrSystemSetClipboardText(lua_State* L) {
  const char* text = luaL_checkstring(L, 1);
  lovrSystemSetClipboardText(text);
  return 0;
}

static int l_lovrSystemGetScrollDelta(lua_State* L) {
  return lua_pushnumber(L, lovrSystemGetScrollDelta()), 1;
}

static int l_lovrSystemSetCursorIcon(lua_State* L){
    int Type = luax_checkenum(L, 1, CursorType, "default");

    lovrSystemSetCursorIcon(Type);

    return 0;
}

static int l_lovrSystemMessageBox(lua_State* L){
    const char* str = lua_tostring(L,1);

    lovrMessageBox(str);

    return 0;
}

#ifdef LOVR_ENABLE_CONTROLLER
static int l_lovrControllerPresent(lua_State* L){
    int id = lua_tointeger(L,1) - 1;

    if (id < 0 || id > 15)
        luaL_argerror(L, 1, "Device id must be between 1 and 16");

    lua_pushboolean(L,lovrSystemControllerPresent(id));
    return 1;
}

static int l_lovrControllerGetName(lua_State* L){
    lua_pushstring(L,lovrSystemControllerGetName(lua_tointeger(L,1) - 1));
    return 1;
}

static int l_lovrControllerUpdateMappings(lua_State* L){
    lovrSystemControllerUpdateMappings(lua_tostring(L,1));
    return 0;
}

static int l_lovrControllerIsButtonDown(lua_State* L){
    int jid = lua_tointeger(L,1) - 1;
    os_gp button = luax_checkenum(L, 2, GamepadButton, NULL);

    lua_pushboolean(L,lovrSystemControllerIsButtonDown(jid, button));

    return 1;
}

static int l_lovrControllerWasButtonPressed(lua_State* L){
    int jid = lua_tointeger(L,1) - 1;
    os_gp button = luax_checkenum(L, 2, GamepadButton, NULL);

    lua_pushboolean(L,lovrSystemControllerWasButtonPressed(jid, button));

    return 1;
}

static int l_lovrControllerWasButtonReleased(lua_State* L){
    int jid = lua_tointeger(L,1) - 1;
    os_gp button = luax_checkenum(L, 2, GamepadButton, NULL);

    lua_pushboolean(L,lovrSystemControllerWasButtonReleased(jid, button));

    return 1;
}

static int l_lovrControllerGetAxis(lua_State* L){
    int jid = lua_tointeger(L,1) - 1;
    os_axis axis = luax_checkenum(L, 2, GamepadAxis, NULL);

    float xy[2] = {0,0};
    int count = lovrSystemControllerGetAxis(xy, jid, axis);

    lua_pushnumber(L, xy[0]);
    if (count == 2)
        lua_pushnumber(L, xy[1]);

    return count;
}

#endif

static const luaL_Reg lovrSystem[] = {
  { "getOS", l_lovrSystemGetOS },
  { "getCoreCount", l_lovrSystemGetCoreCount },
  { "openConsole", l_lovrSystemOpenConsole },
  { "hasPermission", l_lovrSystemHasPermission },
  { "requestPermission", l_lovrSystemRequestPermission },
  { "openWindow", l_lovrSystemOpenWindow },
  { "isWindowOpen", l_lovrSystemIsWindowOpen },
  { "isWindowVisible", l_lovrSystemIsWindowVisible },
  { "isWindowFocused", l_lovrSystemIsWindowFocused },
  { "isWindowFullscreen", l_lovrSystemIsWindowFullscreen },
  { "setWindowFullscreen", l_lovrSystemSetWindowFullscreen },
  { "getWindowWidth", l_lovrSystemGetWindowWidth },
  { "getWindowHeight", l_lovrSystemGetWindowHeight },
  { "getWindowDimensions", l_lovrSystemGetWindowDimensions },
  { "getWindowDensity", l_lovrSystemGetWindowDensity },
  { "pollEvents", l_lovrSystemPollEvents },
  { "isKeyDown", l_lovrSystemIsKeyDown },
  { "wasKeyPressed", l_lovrSystemWasKeyPressed },
  { "wasKeyReleased", l_lovrSystemWasKeyReleased },
  { "hasKeyRepeat", l_lovrSystemHasKeyRepeat },
  { "setKeyRepeat", l_lovrSystemSetKeyRepeat },
  { "getMouseX", l_lovrSystemGetMouseX },
  { "getMouseY", l_lovrSystemGetMouseY },
  { "getMousePosition", l_lovrSystemGetMousePosition },
  { "isMouseDown", l_lovrSystemIsMouseDown },
  { "wasMousePressed", l_lovrSystemWasMousePressed },
  { "wasMouseReleased", l_lovrSystemWasMouseReleased },
  { "isMouseGrabbed", l_lovrSystemIsMouseGrabbed },
  { "setMouseGrabbed", l_lovrSystemSetMouseGrabbed },
  { "getClipboardText", l_lovrSystemGetClipboardText },
  { "setClipboardText", l_lovrSystemSetClipboardText },
  { "_getScrollDelta", l_lovrSystemGetScrollDelta },
  { "setWindowSize", l_lovrSystemSetWindowSize },
  { "setCursorIcon", l_lovrSystemSetCursorIcon },
  { "messageBox", l_lovrSystemMessageBox },
#ifdef LOVR_ENABLE_CONTROLLER
  { "controllerPresent", l_lovrControllerPresent },
  { "controllerGetName", l_lovrControllerGetName },
  { "controllerUpdateMappings", l_lovrControllerUpdateMappings },
  { "controllerIsButtonDown", l_lovrControllerIsButtonDown },
  { "controllerWasButtonPressed", l_lovrControllerWasButtonPressed },
  { "controllerWasButtonReleased", l_lovrControllerWasButtonReleased },
  { "controllerGetAxis", l_lovrControllerGetAxis },
#endif
  { NULL, NULL }
};

int luaopen_lovr_system(lua_State* L) {
  lua_newtable(L);
  luax_register(L, lovrSystem);
  if (lovrSystemInit()) {
    luax_atexit(L, lovrSystemDestroy);
  }
  return 1;
}
