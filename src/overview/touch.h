#pragma once

#include <cstdint>
#include <optional>
#include <set>

namespace umbriel {

  class FilmstripNavigation;

  // Fingers on the overview. One of them works it: lifting it in place is a tap, and moving it drags the filmstrip
  // along. The others do nothing, and a second finger that lands before the first has moved takes its tap back.
  class OverviewTouch {
  public:
    struct Tap {
      double lx = 0;
      double ly = 0;
    };

    explicit OverviewTouch(FilmstripNavigation& navigation) : m_navigation(navigation) {}
    OverviewTouch(const OverviewTouch&) = delete;
    OverviewTouch& operator=(const OverviewTouch&) = delete;

    // A finger that came down on the overview stays its own until it lifts, even after the overview closed.
    bool holds(int32_t id) const { return m_held.contains(id); }

    void down(int32_t id, double lx, double ly);
    void motion(int32_t id, double lx, double ly, uint32_t timeMsec);
    // Where the finger tapped, if it did.
    [[nodiscard]] std::optional<Tap> up(int32_t id, uint32_t timeMsec);
    void cancel(int32_t id);

  private:
    struct Finger {
      int32_t id = 0;
      double lx = 0;
      double ly = 0;
      bool dragging = false;
    };

    bool works(int32_t id) const { return m_finger && m_finger->id == id; }

    FilmstripNavigation& m_navigation;
    std::set<int32_t> m_held;
    // The finger that works the overview. Its position stays where it came down until it drags.
    std::optional<Finger> m_finger;
  };

} // namespace umbriel
