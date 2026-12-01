# Changelog

All notable changes to this skill are listed here. Versions follow [semver](https://semver.org/):
patch = fixes, minor = new presets or flags, major = a change to the manifest format.

## [1.0.0] - 2026-12-01

### Added
- First release. Gemini image generation from Claude Code through the Antigravity CLI (`agy`,
  Google sign-in, no API key): `scripts/gemini_generate.sh`, plus the finisher, preview page and
  batch runner shared in design with
  [chatgpt-images-for-claude](https://github.com/intiquesoftware/chatgpt-images-for-claude) 1.2.0
  (chat-first approval, exact sizes and formats, live results, pause and resume on the plan
  limit).
- Parallel-safe: takes the image the tool saved for this run, not the agent's copy.
- Offline smoke tests with a stub `agy` (36 checks).
