# Lockpaw — notes for Claude

Read the lessons from «Жуки» before UI work (project files: game-lessons/lessons-from-bug-restorers.md, ui-ux-lessons.md, review-rubric.md).

- Never draw final art in code (no emoji, no SF Symbols as art). Current shapes in `LockView`/`GameView` are placeholders to be replaced by Igor's Gemini art; new art = write Gemini prompts for Igor in one consistent style (anchor: screen_a_warm.png).
- iPhone only. Layout must fit SE through Pro Max: nothing wider than the screen, 16 pt side margins, text ≥ 12 pt, no "…" truncation, no scrolling screens, no system alerts/menus.
- Game rules live in `LockpawCore` and must stay UI-free and covered by tests. Every generated level must be solvable with exact par (`GeneratorTests`).
- Privacy manifest when SDKs arrive: NSPrivacyTracking=false and no tracking-domains key (TN3181).
