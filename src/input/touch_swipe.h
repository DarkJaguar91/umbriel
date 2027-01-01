#pragma once

#include <cstdint>
#include <map>
#include <ranges>

namespace umbriel {

  class Gestures;

  // Follows the fingers on a touchscreen and offers them to the gestures as a swipe each time another one lands. Once
  // the gestures take them, they belong to the swipe until the last one lifts, and no client hears of them.
  class TouchSwipe {
  public:
    explicit TouchSwipe(Gestures& gestures) : m_gestures(gestures) {}
    TouchSwipe(const TouchSwipe&) = delete;
    TouchSwipe& operator=(const TouchSwipe&) = delete;

    bool ownsFingers() const { return m_phase != Phase::None; }
    auto fingers() const { return std::views::keys(m_fingers); }

    // `onPanel` marks a finger on a panel, such as an on-screen keyboard: several of those are typing, not swiping.
    void down(int32_t id, double lx, double ly, bool onPanel);
    void motion(int32_t id, double lx, double ly, uint32_t timeMsec);
    // The swipe moves once per frame, by the mean travel of its fingers.
    void frame();
    // The first finger to lift ends the swipe.
    void up(int32_t id, bool cancelled, uint32_t timeMsec);

  private:
    enum class Phase : uint8_t { None, Swiping, Over };
    struct Finger {
      double lx = 0;
      double ly = 0;
      bool onPanel = false;
    };

    Gestures& m_gestures;
    std::map<int32_t, Finger> m_fingers;
    Phase m_phase = Phase::None;
    // Travel of all fingers together since the last frame.
    double m_dx = 0;
    double m_dy = 0;
    uint32_t m_motionTime = 0;
  };

} // namespace umbriel
