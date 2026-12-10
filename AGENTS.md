# Repository instructions

- This repository is the canonical source for the leanGPT macOS app. Make future app changes here.
- Build with `zsh build.sh`. The generated `leanGPT.app` stays out of Git.
- Run the relevant synthetic checks with `zsh test.sh`, `zsh test-history.sh`, and `python3 test_file_tools.py` after changes to those components. Keep test data isolated from personal chats and files.
- Do not commit local chat histories, screenshots, credentials, or build caches.
- The user’s macOS interface is English. Use English macOS menu, button, and settings names in instructions.
