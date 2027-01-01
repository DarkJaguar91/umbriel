#include "overview/touch.h"

#include "core/drag_threshold.h"
#include "overview/filmstrip_navigation.h"

#include <cmath>
#include <utility>

namespace umbriel {

  void OverviewTouch::down(int32_t id, double lx, double ly) {
    m_held.insert(id);
    if (m_held.size() == 1) {
      m_finger = {.id = id, .lx = lx, .ly = ly};
    } else if (m_finger && !m_finger->dragging) {
      m_finger.reset();
    }
  }

  void OverviewTouch::motion(int32_t id, double lx, double ly, uint32_t timeMsec) {
    if (!works(id)) {
      return;
    }
    if (!m_finger->dragging) {
      if (std::hypot(lx - m_finger->lx, ly - m_finger->ly) < kDragThreshold) {
        return;
      }
      m_finger->dragging = true;
      m_navigation.begin(nullptr, NavigationSource::Touch, m_finger->lx, m_finger->ly);
    }
    // The content follows the finger, so the filmstrip scrolls against its travel.
    const double dx = std::exchange(m_finger->lx, lx) - lx;
    const double dy = std::exchange(m_finger->ly, ly) - ly;
    if (m_navigation.touching()) {
      m_navigation.update(dx, dy, timeMsec);
    }
  }

  std::optional<OverviewTouch::Tap> OverviewTouch::up(int32_t id, uint32_t timeMsec) {
    m_held.erase(id);
    if (!works(id)) {
      return std::nullopt;
    }
    const Finger finger = *std::exchange(m_finger, std::nullopt);
    if (finger.dragging) {
      m_navigation.end(false, timeMsec, NavigationSource::Touch);
      return std::nullopt;
    }
    return Tap{.lx = finger.lx, .ly = finger.ly};
  }

  void OverviewTouch::cancel(int32_t id) {
    m_held.erase(id);
    if (works(id)) {
      m_finger.reset();
      m_navigation.end(true, 0, NavigationSource::Touch);
    }
  }

} // namespace umbriel
