#include "system/system.h"
#include "event/event.h"
#include "core/os.h"
#include "util.h"
#include <stdatomic.h>
#include <string.h>

#ifdef LOVR_ENABLE_CONTROLLER
#include "core/glfw_controller.h"
#endif

static atomic_uint ref;

enum {
  DOWN = (1 << 0),
  PRESSED = (1 << 1),
  RELEASED = (1 << 2)
};

static struct {
  bool keyRepeat;
  uint8_t keyState[OS_KEY_COUNT];
  uint8_t nextKeyState[OS_KEY_COUNT];
  uint8_t mouseState[8];
  uint8_t nextMouseState[8];
  double mouseX;
  double mouseY;
  double scrollDelta;
} state;

static void onKey(os_button_action action, os_key key, uint32_t scancode, bool repeat) {
  if (repeat && !state.keyRepeat) return;

  if (action == BUTTON_PRESSED) {
    state.nextKeyState[key] |= DOWN | PRESSED;
  } else {
    state.nextKeyState[key] |= RELEASED;
    state.nextKeyState[key] &= ~DOWN;
  }

  lovrEventPush((Event) {
    .type = action == BUTTON_PRESSED ? EVENT_KEYPRESSED : EVENT_KEYRELEASED,
    .data.key.code = key,
    .data.key.scancode = scancode,
    .data.key.repeat = repeat
  });
}

static void onText(uint32_t codepoint) {
  Event event;
  event.type = EVENT_TEXTINPUT;
  event.data.text.codepoint = codepoint;
  memset(&event.data.text.utf8, 0, sizeof(event.data.text.utf8));
  utf8_encode(codepoint, event.data.text.utf8);
  lovrEventPush(event);
}

static void onMouseButton(int button, bool pressed) {
  if ((size_t) button < COUNTOF(state.mouseState)) {
    if (pressed) {
      state.nextMouseState[button] |= DOWN | PRESSED;
    } else {
      state.nextMouseState[button] |= RELEASED;
      state.nextMouseState[button] &= ~DOWN;
    }
  }

  lovrEventPush((Event) {
    .type = pressed ? EVENT_MOUSEPRESSED : EVENT_MOUSERELEASED,
    .data.mouse.x = state.mouseX,
    .data.mouse.y = state.mouseY,
    .data.mouse.button = button
  });
}

static void onMouseMove(double x, double y) {
  lovrEventPush((Event) {
    .type = EVENT_MOUSEMOVED,
    .data.mouse.x = x,
    .data.mouse.y = y,
    .data.mouse.dx = x - state.mouseX,
    .data.mouse.dy = y - state.mouseY
  });

  state.mouseX = x;
  state.mouseY = y;
}

static void onWheelMove(double deltaX, double deltaY) {
  state.scrollDelta += deltaY;
  lovrEventPush((Event) {
    .type = EVENT_MOUSEWHEELMOVED,
    .data.wheel.x = deltaX,
    .data.wheel.y = deltaY,
  });
}

static void onPermission(os_permission permission, bool granted) {
  lovrEventPush((Event) {
    .type = EVENT_PERMISSION,
    .data.permission.permission = permission,
    .data.permission.granted = granted
  });
}

static void onFileDrop(const char* path) {
  lovrEventPush((Event) {
    .type = EVENT_FILEDROPPED,
    .data.drop.path = (char*) path
  });
}

static void onQuit(void) {
  lovrEventPush((Event) { .type = EVENT_QUIT, .data.quit.display = DISPLAY_WINDOW });
}

static void onVisible(bool visible) {
  lovrEventPush((Event) {
    .type = EVENT_VISIBLE,
    .data.visible.visible = visible,
    .data.visible.display = DISPLAY_WINDOW
  });
}

static void onFocus(bool focused) {
  lovrEventPush((Event) {
    .type = EVENT_FOCUS,
    .data.focus.focused = focused,
    .data.focus.display = DISPLAY_WINDOW
  });
}

#ifdef LOVR_ENABLE_CONTROLLER
static void onControllerChanged(int jid, bool connected) {
    lovrEventPush((Event){
        .type = EVENT_CONTROLLER_CHANGED,
        .data.controllerChanged.state = connected,
        .data.controllerChanged.jid = jid
    });
}

static void onControllerButton(int jid, int button, bool newState) {
    lovrEventPush((Event){
        .type = EVENT_CONTROLLER_BUTTON,
        .data.controllerButton.jid = jid,
        .data.controllerButton.button = button,
        .data.controllerButton.state = newState
    });
}
#endif

bool lovrSystemInit(void) {
  if (!lovrModuleAcquire(&ref)) return true;
  os_on_key(onKey);
  os_on_text(onText);
  os_on_mouse_button(onMouseButton);
  os_on_mouse_move(onMouseMove);
  os_on_mousewheel_move(onWheelMove);
  os_on_file_drop(onFileDrop);
  os_on_permission(onPermission);
  os_get_mouse_position(&state.mouseX, &state.mouseY);

#ifdef LOVR_ENABLE_CONTROLLER
  os_controller_set_callbacks(onControllerButton, onControllerChanged);
#endif

  lovrModuleReady(&ref);
  return true;
}

void lovrSystemDestroy(void) {
  if (!lovrModuleRelease(&ref)) return;
  os_on_key(NULL);
  os_on_text(NULL);
  os_on_file_drop(NULL);
  os_on_permission(NULL);
  memset(&state, 0, sizeof(state));
  lovrModuleReset(&ref);
}

const char* lovrSystemGetOS(void) {
  return os_get_name();
}

void lovrSystemOpenConsole(void) {
  os_open_console();
}

uint32_t lovrSystemGetCoreCount(void) {
  return os_get_core_count();
}

void lovrSystemRequestPermission(Permission permission) {
  os_request_permission((os_permission) permission);
}

bool lovrSystemOpenWindow(os_window_config* window) {
  lovrAssert(os_window_open(window), "Could not open window");
  os_on_quit(onQuit);
  os_on_visible(onVisible);
  os_on_focus(onFocus);
  return true;
}

bool lovrSystemIsWindowOpen(void) {
  return os_window_is_open();
}

bool lovrSystemIsWindowVisible(void) {
  return os_window_is_visible();
}

bool lovrSystemIsWindowFocused(void) {
  return os_window_is_focused();
}

bool lovrSystemIsWindowFullscreen(void) {
  return os_window_is_fullscreen();
}

void lovrSystemSetWindowFullscreen(bool fullscreen) {
  os_window_set_fullscreen(fullscreen);
}

void lovrSystemGetWindowSize(uint32_t* width, uint32_t* height) {
  os_window_get_size(width, height);
}

float lovrSystemGetWindowDensity(void) {
  return os_window_get_pixel_density();
}

void lovrSystemPollEvents(double timeout) {
  state.scrollDelta = 0.;
  os_poll_events(timeout);
#ifdef LOVR_ENABLE_CONTROLLER
  os_controller_poll();
#endif
  memcpy(state.keyState, state.nextKeyState, sizeof(state.keyState));
  memcpy(state.mouseState, state.nextMouseState, sizeof(state.mouseState));
  for (size_t i = 0; i < COUNTOF(state.keyState); i++) state.nextKeyState[i] &= DOWN;
  for (size_t i = 0; i < COUNTOF(state.mouseState); i++) state.nextMouseState[i] &= DOWN;
}

bool lovrSystemIsKeyDown(int keycode) {
  return state.keyState[keycode] & DOWN;
}

bool lovrSystemWasKeyPressed(int keycode) {
  return state.keyState[keycode] & PRESSED;
}

bool lovrSystemWasKeyReleased(int keycode) {
  return state.keyState[keycode] & RELEASED;
}

bool lovrSystemHasKeyRepeat(void) {
  return state.keyRepeat;
}

void lovrSystemSetKeyRepeat(bool repeat) {
  state.keyRepeat = repeat;
}

void lovrSystemGetMousePosition(double* x, double* y) {
  *x = state.mouseX;
  *y = state.mouseY;
}

bool lovrSystemIsMouseDown(int button) {
  if ((size_t) button > COUNTOF(state.mouseState)) return false;
  return state.mouseState[button] & DOWN;
}

bool lovrSystemWasMousePressed(int button) {
  if ((size_t) button > COUNTOF(state.mouseState)) return false;
  return state.mouseState[button] & PRESSED;
}

bool lovrSystemWasMouseReleased(int button) {
  if ((size_t) button > COUNTOF(state.mouseState)) return false;
  return state.mouseState[button] & RELEASED;
}

bool lovrSystemIsMouseGrabbed(void){
    return os_get_mouse_mode() == MOUSE_MODE_GRABBED;
}

void lovrSystemSetMouseGrabbed(bool grabbed){
    os_set_mouse_mode(grabbed ? MOUSE_MODE_GRABBED : MOUSE_MODE_NORMAL);
    if (!grabbed)
        os_get_mouse_position(&state.mouseX, &state.mouseY);
}

// This is kind of a hacky thing for the simulator, since we're kinda bad at event dispatch
float lovrSystemGetScrollDelta(void) {
  return state.scrollDelta;
}

const char* lovrSystemGetClipboardText(void) {
  return os_get_clipboard_text();
}

void lovrSystemSetClipboardText(const char* text) {
  os_set_clipboard_text(text);
}

void lovrSystemSetWindowSize(uint32_t width, uint32_t height) {
  os_set_window_size(width,height);
}

void lovrSystemSetCursorIcon(int Icon){
    os_set_cursor_icon(Icon);
}

void lovrMessageBox(const char* message){
    os_window_message_box(message);
}

#ifdef LOVR_ENABLE_CONTROLLER

bool lovrSystemControllerPresent(int at){
    return os_controller_is_active(at);
}

const char* lovrSystemControllerGetName(int at){
    return os_controller_get_name(at);
}

void lovrSystemControllerUpdateMappings(const char* m){
    os_controller_update_mappings(m);
}

bool lovrSystemControllerIsButtonDown(int at, int button){
    return os_controller_get_button_down(at, button);
}

bool lovrSystemControllerWasButtonPressed(int at, int button){
    return os_controller_button_pressed(at, button);
}

bool lovrSystemControllerWasButtonReleased(int at, int button){
    return os_controller_button_released(at, button);
}

int lovrSystemControllerGetAxis(float* to, int at, int axis){
    return os_controller_get_axes(to, at, axis);
}

#endif
