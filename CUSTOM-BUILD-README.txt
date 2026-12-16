TurnOver Developer – experimental web sentence navigation patch
Base: official build 25.3, commit 850183d8059428cd048ed24baa79d71b5e973462.

Changes: sentence units span soft-wrapped buffer lines; contiguous UTF-16 ranges
assign whitespace to adjacent sentences; browser marker fallback uses paragraph
text. Native editor code and keyboard bindings are unchanged. Added regression
tests to the existing test runner. The original GPL license remains in place.

Build on GitHub without Xcode on your Mac:
1. Extract this ZIP on Windows. Open the extracted folder containing build.sh.
2. Create an empty public repository at https://github.com/new (do not initialize
   with a README, license or gitignore). Public means the source is visible to
   everyone. It contains open-source code; do not put personal files in it.
3. Install Git for Windows if necessary. Open PowerShell in the extracted folder.
4. Run these commands, replacing YOURNAME and REPO with your GitHub details:
   git init -b main
   git add .
   git commit -m "TurnOver web sentence navigation experiment"
   git remote add origin https://github.com/YOURNAME/REPO.git
   git push -u origin main
   If Git asks for an identity, configure user.name and user.email first.
   Authenticate through Git Credential Manager or your usual GitHub login.
5. Open your GitHub repository, Actions, Build and test. The push should start it.
   If not, select Run workflow. Open the completed successful run and download
   TurnOver-Developer-Sentences from Artifacts. Extract the outer ZIP, then move
   the inner ZIP to the Mac and extract it there (preserves bundle metadata).
6. Quit the official TurnOver first and keep it installed. Open the Developer
   app on the Mac; macOS may require approval under Privacy & Security and new
   Accessibility and Input Monitoring permissions. This is ad hoc signed, not
   notarized. Do not turn off Gatekeeper globally. If the app fails to open,
   report the exact error. The default build is for Apple Silicon.
7. In Safari browse mode, test TurnOver+Command+Page Down / Page Up with long
   paragraphs, multiple sentences, Arabic question marks and links. Check that
   a complete sentence is read at each step and that moving back returns to it.
   Quit the developer app to return to the official app or VoiceOver.

Validation: Swift syntax parsing performed on Linux; native compilation,
regression tests and live accessibility checks have not yet been performed.
