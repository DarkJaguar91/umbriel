#include "input/touch_swipe.h"

#include "input/gestures.h"

#include <algorithm>
#include <utility>

namespace umbriel {

  void TouchSwipe::down(int32_t id, double lx, double ly, bool onPanel) {
    m_fingers[id] = {.lx = lx, .ly = ly, .onPanel = onPanel};
    if (m_phase == Phase::Over
        || std::ranges::any_of(m_fingers, [](const auto& finger) { return finger.second.onPanel; })) {
      return;
    }
    if (m_gestures.beginTouchSwipe(static_cast<uint32_t>(m_fingers.size()), lx, ly)) {
      m_phase = Phase::Swiping;
      m_dx = m_dy = 0;
    }
  }

  void TouchSwipe::motion(int32_t id, double lx, double ly, uint32_t timeMsec) {
    const auto it = m_fingers.find(id);
    if (it == m_fingers.end()) {
      return;
    }
    m_dx += lx - std::exchange(it->second.lx, lx);
    m_dy += ly - std::exchange(it->second.ly, ly);
    m_motionTime = timeMsec;
  }

  void TouchSwipe::frame() {
    const double dx = std::exchange(m_dx, 0);
    const double dy = std::exchange(m_dy, 0);
    if (m_phase == Phase::Swiping && (dx != 0 || dy != 0)) {
      const auto fingers = static_cast<double>(m_fingers.size());
      m_gestures.updateTouchSwipe(dx / fingers, dy / fingers, m_motionTime);
    }
  }

  void TouchSwipe::up(int32_t id, bool cancelled, uint32_t timeMsec) {
    m_fingers.erase(id);
    if (m_phase == Phase::Swiping) {
      m_phase = Phase::Over;
      m_gestures.endTouchSwipe(cancelled, timeMsec);
    }
    if (m_fingers.empty()) {
      m_phase = Phase::None;
    }
  }

} // namespace umbriel
