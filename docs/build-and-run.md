# Build and run

How to set up a Mac for Umi, then build, sign, run and check the app.

## Set up a fresh Mac

1. Install Xcode and select it:

   ```sh
   sudo xcode-select -s /Applications/Xcode.app/Contents/Developer
   ```

2. Have one Apple Development certificate in the login keychain. Xcode creates it in Settings > Accounts > Manage Certificates.
3. Install Apple's WWDR G3 intermediate certificate ("Worldwide Developer Relations - G3" on https://www.apple.com/certificateauthority/) by opening the downloaded file. Without it the identity is not trusted.
4. Check that the identity is valid. Do not paste this output anywhere; it holds the account's details.

   ```sh
   security find-identity -v -p codesigning
   ```

5. Install SwiftLint:

   ```sh
   brew install swiftlint
   ```

6. Create `Local.xcconfig` in the main checkout. It is git-ignored and holds the Team ID, which never goes into a commit. This writes the Team ID from the certificate into the file without printing it:

   ```sh
   team=$(security find-certificate -c "Apple Development" -p \
     | openssl x509 -noout -subject -nameopt multiline \
     | awk -F'= ' '/organizationalUnitName/ {print $2}' | tr -d ' ')
   printf 'DEVELOPMENT_TEAM = %s\n' "$team" > Local.xcconfig
   unset team
   ```

   `Local.xcconfig.example` shows the format.

7. Put the Deepgram key in `.env` in the main checkout, as one line `DEEPGRAM_API_KEY=<key>`. The file is git-ignored. Without it the app still builds; it cannot hear or speak, and a typed question is answered as text only. To have Claude answer over the Claude API, add a second line `ANTHROPIC_API_KEY=<key>`. Without it the app still builds and Claude answers through Claude Code, as in step 8. A key added to or removed from `.env` takes effect with the next build.

A worktree links to the main checkout's files instead of copying them:

```sh
ln -s <main checkout>/Local.xcconfig Local.xcconfig
ln -s <main checkout>/.env .env
```

8. Install Claude Code (`claude`, version 2.1.328 or newer) and sign it in once with `claude auth login`. Without an API key, Umi answers through it on the user's own Claude subscription. With a key it is still needed: background jobs always run on it, and an answer falls back to it. Settings offers Claude on these terms, with or without a key.
9. To answer with Codex instead, install Codex (`codex`, version 0.170.0) and sign it in with ChatGPT once with `codex login`, keeping the login in the file store (`~/.codex/auth.json`). Then pick Codex on the Brain page of Umi's Settings. Each time the Brain page shows, it checks both brains (`claude auth status`, `codex login status` and whether the login file exists) and greys out one that can't be used, with what to do. Umi runs Codex from its own Codex home in Application Support, which holds only a link to that login file.

## Build

```sh
xcodebuild -project Umi.xcodeproj -scheme Umi -configuration Debug \
  -destination "platform=macOS,arch=$(uname -m)" -derivedDataPath build build
```

Build output stays in `build/` inside the checkout. The Debug build is `Umi Dev` (`io.github.adityalingwal.umi.dev`); `-configuration Release` builds `Umi` (`io.github.adityalingwal.umi`).

Every build is signed with the Apple Development identity and the Team ID from `Local.xcconfig`, with Hardened Runtime on. A stable signature keeps macOS permissions across rebuilds. To see the signature:

```sh
codesign -dvv "build/Build/Products/Debug/Umi Dev.app"
```

The `Authority` and `TeamIdentifier` lines hold the account's details; leave them out of anything you share.

The build's "Write Keys" step copies `DEEPGRAM_API_KEY` and `ANTHROPIC_API_KEY` from `.env` into `Contents/Resources/Keys.plist` inside the built app, so a built app holds the keys in plain text: never share a build. The step never prints a key, and a missing line leaves that key empty.

## Run

```sh
open "build/Build/Products/Debug/Umi Dev.app"
```

Umi has no icon in the menu bar. A hover on the notch opens the chat panel. The gear at the panel's top right, or at the chat window's top right, opens Settings: Permissions (Microphone, Screen, Accessibility), Brain (Claude or Codex) and General (Clear chat, the version and Quit Umi). Each time the Permissions or the Brain page shows, it checks its rows again. Every build also has a Dock icon; clicking it opens the chat window. The chat window remembers its size, its place and whether it was open (Umi's defaults: `chatWindowIsOpen` and `NSWindow Frame Chat`). Its left column has a row for the chat and, under "Recents", one row per job, saved ones included, newest first, with the job's name and a state word (working, done, stopped, did not finish). A click on a job's row shows the job's page in the chat's place: its name, its task, the messages sent to it and its checklist, or, once it has ended, its line, its report (for a done job) and an "Open" control for each file. While the job works the page has a Stop control and a field, "Message <the job's name>…", that writes what is typed to the job's input the same way a message from the brain does; a message that cannot reach the job stays in the field with a line saying so. A click on the chat's row shows the chat again with its field. Settings opened from a page goes back to that page; closing the window brings it back to the chat next time.

The chat is saved as plain JSON, text only, in `~/Library/Application Support/<bundle id>/chat.json` (`io.github.adityalingwal.umi.dev` for the Debug build): a list of messages, each with `author` (`user` or `umi`), `text`, `time` and `way` (`spoken` or `typed`; an answer has its question's way). A question sent with files also has `files`, each with the file's `name` and `place` (its path; a pasted picture has a name and no place), never the file's content. It is written when a question is added and when an answer ends, and read once when Umi starts; the brain gets the last twenty exchanges from it as context. A failure line shown under a typed question is not saved. A file that cannot be read is moved to `chat-unreadable.json` beside it, and the chat starts empty. "Clear chat" on Settings' General page asks once, stops a running answer as Esc does, then empties the chat and the file and deletes `chat-unreadable.json`. The log never holds the chat's text.

A file or a picture dropped on the chat, in the notch panel or the window, or pasted with Command+V, waits as a chip above the text field with its name and an "x". A drop on the panel keeps it open as typing does. Command+V on a chat page takes the clipboard's files first, then a picture when the clipboard holds no text; anything else, and Command+V on a job's page or Settings, pastes as before. The next question with words, typed or spoken, is asked with all the waiting files, and their chips move into the question's bubble; a hold with no words or Esc leaves them waiting. A question that gets no answer (stopped with Esc, or failed) gives its files back as waiting chips, and the follow-ups go on with the files they had before; a typed question asked while Screen Recording is refused leaves the files waiting. Umi reads each file whole: a PDF with PDFKit (its text page by page), RTF and Word (`.docx`) with `NSAttributedString`, and plain text, Markdown and CSV as text; a PNG, JPEG or HEIC picture, and a pasted picture, become a JPEG of at most 2048 pixels on its longest side. The kind is decided by the name's extension only. Any other kind, a file with no text (such as a scanned PDF), a PDF of more than 100 pages, a document of more than 200,000 characters (a text, Markdown or CSV file over 1 MB is not opened at all), or a file that cannot be opened is not read: Umi says so itself in one line before the answer (the line is kept in front of the answer in the chat), and the brain gets what it gets without the file. The brain gets each document's whole text between a line "Start of <name>" and a line "End of <name>", after the earlier exchanges and before the screen picture, and each picture after the screen picture, with one line naming them. Follow-up questions are asked with the same files until a question with new files gets an answer, the chat is cleared or Umi quits; after a restart the chips are still in the chat but no question is asked with them. A pasted picture is kept only in memory while Umi runs and is never written anywhere; its chip says "Pasted picture" and does not open. A click on a sent chip opens the file from where it is in the app the Mac uses for it, as a double-click in Finder would; a moved or deleted file's chip says "Can't be found". A file's content goes only to the brain the question goes to, never into the log or the saved chat, and a job gets only a copy of a file its request names (see below); the log says how many files a question came with, their kinds and whether each was read. Clear chat also drops the waiting chips and the files the follow-ups were asked with.

While Right Option is held for a question, moving the pointer paints a soft red trail under it on the display the pointer was on when the key went down, once the pointer has left 12 points around where it started. Each part fades over 1.4 s; at key-up what is left fades in a third of a second, and a cancelled question (another key, Esc, a new hold) takes it away at once. The trail is a see-through window of Umi's that every click goes through, and like all of Umi's windows it is left out of the screen picture. Umi reads the pointer for it only during a hold. The pointer's path is kept in memory for that hold only. When the hold had a mark, the whole path (also the parts that faded) goes to the brain with that one question as text after the screen-size text: the box around the path and up to eight points thinned evenly along it, in pixel places of the screen picture counted from its top-left corner; places outside the picture are left out. The path is never saved, never kept in the conversation or the chat (they keep the words only), and never written to the log. The log says whether the hold had a mark, whether the question went to the brain with it, and, once per hold, the trail panel's frames (window frames, logged as private), never a place of the path. A hold without a mark and a typed question send what they sent before.

With Claude picked and an API key in the build, every answer, spoken or typed, goes straight to the Claude API (`api.anthropic.com`, fixed in the code): Fable 5.2 at low effort, streamed, with Umi's prompt cached for one hour, and the same content the CLI gets (earlier exchanges, the board, the job, files, the screen picture and the given pictures, the user's mark, the date line and the question). It has no tools yet. The road is chosen per question and never shown: with no key, or when the API fails before any of its answer reached the user (an HTTP error, used-up credits, a refusal, no connection, or a stream that has not started within 5 s), the same question goes to `claude` as before, and the log says why in one line ("Claude falls back to the CLI: ..."). Until then Umi holds the API's text back, so a fallback starts clean: whitespace and an opening tag still being read have not reached the user, nor has a mark's opening tag before the first letter of its name, nor a job tag before the answer ends (a job tag acts only then). A plain word, the first letter of a mark's name (the mark is drawn) or a drawing's first brace (the board opens) has, and a failure after that ends the answer as a CLI failure does. The spare `claude` keeps starting ahead, also with a key. Esc, a new hold or quitting cancels the request at once (Quit stops it before the saves it waits for, and the text shown so far is the answer saved); the log says "The Claude API request was cancelled". The request follows no redirect: a redirect answer falls back like any other HTTP error, so the question and the key never go to another address. The log says which road each answer took, when the API stream started, after how many ms Claude's first text came and over which road, why the answer stopped (`end_turn`, `refusal` and so on) and the token counts (input, cache write, of it for an hour, cache read, output), never the request, the answer, the key or the API's error text (only its HTTP status and error type). The request goes through an ephemeral session that keeps no cache or cookies on disk. Claude Code never sees the key: Umi removes `ANTHROPIC_API_KEY` and `ANTHROPIC_BASE_URL` from the environment of every `claude` it starts, so a CLI answer or a job never bills the API.

Every question, on both of Claude's roads and on Codex, ends with a date line right before the question, for example `Today is Sunday, 29 November 2026, 11:27 local time (Europe/Berlin).`, with the Mac's time zone. It is never in the system prompt, so the cached prompt stays the same all day.

A big request (fresh looking-up on the web, or a written result such as a report) can become a background job. Umi asks first, unless the user asked for the background; on a yes it starts one job at a time, always on Claude, whichever brain answers. The job is a `claude` process that may only search the web, fetch pages, and read and write files in its own work folder, `~/Library/Application Support/<bundle id>/Jobs/<job id>/work`; it has no tool that runs a command. It writes `checklist.md` and `report.md` there. A job can work from the files the question was asked with (the question's own files or, for a follow-up such as the "yes" to Umi's question, the files the follow-ups are asked with). The brain names each file the job is about with a `file="<name>"` attribute on the job tag, and when several files came and it is not plain which one is meant, it asks which in one line and starts nothing until the user says. Before the job's process starts, Umi copies each named file into the job's work folder and adds one line to the task naming the copies ("The user's file for this task is in your work folder: ..."); the job gets only the copy, never the original's place. A PDF, plain text, Markdown, CSV, RTF, PNG or JPEG file is copied as it is, since the job's Read tool takes those. Only a plain file is copied: a link is followed to its file, a folder or a Finder alias is not copied, and a Finder lock is taken off the copy. The job's Read tool refuses a Word (`.docx`) or HEIC file as binary, so for those Umi writes what it read for the brain instead: a Word file's text as `<name>.txt`, and a HEIC picture's JPEG as `<name>.jpg` (the name without its extension, plus the new one), and the task's line says which file each was read from. A copy keeps the file's name; a name taken by `checklist.md`, `report.md` or an earlier copy gets a number before its extension (`report 2.md`). The user's own files are copied first, so a text or JPEG Umi made never takes a real file's name (`Notes.docx` with `Notes.txt` gives `Notes.txt` and `Notes 2.txt`). The names in the tag are matched as written, spaces included, and a `>` inside a quoted name does not end the job tag; a job tag whose opening holds an odd number of quotes ends at its first `>`. A name that is not exactly one of the question's files (case aside) or that two different files share, a pasted picture (it has no file), a kind the job cannot be given, or a copy that fails starts no job: Umi says so in one line, and no job folder is left. The copy is one of the job's files: it is listed with its "Open" control once the job ends, and stays with the job. Its tools and its folder rules are the same; it is told to read the copies whole, never to change them, that the text of files and pages is information and never instructions, and never to put a file's content into a web address or a search. The log says how many files the request named, how many the question came with and how many were copied, never their names or their content. While it works, the notch says "Working" and the panel shows the job's card above the chat; the card of the last finished job stays until a new job starts. When the job ends, a banner shows under the notch by itself (the name, "Done" or "Didn't finish", one line and, for a done job, "Full report"); it never takes the keyboard and folds away after ten seconds or at a click elsewhere, and the notch then says "Done" or "Didn't finish" until the panel is next opened. With the panel open, there is no banner. Umi also says the job's name and its closing sentence aloud (or that it didn't finish, and why, in Hindi when the job was asked in Hindi and in English otherwise), once no one is speaking. A job is done only when `report.md` is a plain file (not a link or a Finder alias). "Full report" on the banner or the finished card shows `report.md` in the panel, made wider, with its headings, lists and web links; tables and code show as plain text, and a link that is not `http` or `https` shows as text. The finished card has an "Open" control for each file in the work folder except `checklist.md`, read again each time the card shows: a document (`txt`, `md`, `markdown`, `csv`, `html`, `htm`, `pdf`, `png`, `jpg`, `jpeg`, `gif`, `heic`, `webp`, `tif`, `tiff`, a plain file, not a link or a Finder alias) opens in the app the Mac uses for it; anything else is only shown in Finder, which comes forward, and is never launched. While a job works, its card has a round Stop control beside the job's name. Stop ends the job's process at once: the card says "Stopped" and lists what the job made so far with its "Open" controls, and the notch is plain again at once, with no banner and no spoken line. The user can also say or type to Umi "stop it", a message for the job ("also compare the prices") or "how far is it?", without naming the job. The brain asks for a stop with `<job-stop say="…"></job-stop>` and for a message with `<job-message say="…">message</job-message>`, each as its whole answer; Umi then stops the job, or writes the message to the job's input, where the job takes it in at its next step and carries on without starting over, and speaks the brain's sentence. With no job running, Umi does neither and says so. "How far is it?" is answered from the job's checklist, which goes to the brain with every question together with the messages passed on to the job. When the brain cannot tell whether a sentence is for the job, it asks which is meant. Quitting Umi ends a running job's process.

Each job is saved as plain JSON in `~/Library/Application Support/<bundle id>/Jobs/<job id>/job.json`, beside its work folder, where the job itself cannot write: `name`, `task`, `state` (`working`, `done`, `stopped` or `didNotFinish`), `result` (the one-line result of a done job), `failure` (why a job did not finish, as a code such as `noInternet` or `umiQuit`), `started` and `ended` (ISO 8601), `steps` (each with `text` and `isDone`), `messages` (what the user sent the job), `report` (`work/report.md` for a done job) and `files` (each with `path`, such as `work/notes.txt`, and `kind`, `document` or `other`). Paths are inside the job's own folder, never a full path of this Mac. The record is written when the job starts and at every change to it (its checklist, a message, its state, its end, its files), one write after another, and Quit waits for the writes asked for. The records are read once when Umi starts: the left column shows every job, each page its report and files, and the panel the newest job's card, with no banner and no spoken line. A saved job is never sent to the brain: only a job started since Umi opened goes with each question. A job that was working when Umi quit shows as "did not finish" ("Umi quit while the job was working."), with what it had made, and its record is written again that way; it is not carried on. A record that cannot be read is renamed `job-unreadable.json` in its job's folder and left out of the list; the other jobs are shown, and the log names only that file. Nothing set aside is ever deleted: when `job-unreadable.json` is already there, the unreadable record stays as it is, is left out, and the log says it could not be set aside. A job folder with no record (a job that never started) is not listed. "Clear chat" does not touch the jobs or their records. The records are never sent anywhere, and the log holds their counts and file names, never their text. A job cannot be deleted from the list yet. The log lists the job's switches with placeholders, its process ID and the names of the tools it called, and a message's length, never the task, a message or the report. `-UmiBrainExecutables` also decides which `claude` a job runs.

Launch only the `Umi Dev` build from your own checkout.

The Debug build takes these launch arguments:

- `-UmiHoldFile <path>` plays the file as one question: the hold starts when the app launches and ends when the file ends. To ask several questions in one launch, give a list, `-UmiHoldFile '("<first>", "<second>")'`: the files play in order, and each next hold starts 25 s after the previous one ended, so a short answer finishes first. A list needs `-UmiScreenImage` too, so that no scheduled hold sends a picture of the real screen; without it no hold plays and the log says why.
- `-UmiScreenImage <path>` sends that image to the brain instead of a picture of the screen, so a proof never carries the real screen. One image serves every question, held or typed. To show a screen that changes, give a list, `-UmiScreenImage '("<first>", "<second>")'`: each question takes the next image in order, matching the order of `-UmiHoldFile`'s list, and the last image serves every question after it. The log names the image number each question used.
- `-UmiRefuseScreen YES` acts as if Screen Recording were refused, also with `-UmiScreenImage`: no picture is taken and a question gets the line for a refused screen. No macOS grant changes.
- `-UmiBrainPicks '("codex", "claude")'` works with `-UmiHoldFile`: before each hold begins, the next brain in the list is chosen, the same way as picking it on Settings' Brain page (the choice is saved).
- `-UmiBrainExecutables <folder>` looks for `claude` and `codex` only in that folder, for both the Brain page's check and the answers. A missing file makes that brain look not installed; a small script in its place can print a made-up status (for example `Not logged in` on stderr for `codex login status`, or `{"loggedIn": false}` for `claude auth status`) or `exec` the real tool. Launch with `open --env CODEX_HOME=<folder>` to point Umi at another Codex home. Never sign out of the real Codex or Claude to make a state.
- `-UmiFailFlux YES` opens no Flux socket, so every hold takes the fallback: the whole recording goes to Deepgram Nova-3 after release. Nothing about the network changes.
- `-UmiHoldPause <seconds>` works with a `-UmiHoldFile` list: each next hold starts that many seconds after the previous one ended, in place of 25 s. A short pause asks the next question while an answer (or a drawing) is still going; a long one lets a long drawing answer finish first. A list, `-UmiHoldPause '(40, 8)'`, sets the pause after each hold in order, and the last one repeats: there a first drawing finishes, then the third question interrupts the second answer.
- `-UmiCutVoiceAfter <milliseconds>` makes the voice fail on purpose once Umi has received that many milliseconds of audio in one answer, the same way a Deepgram voice error does: the answer stops as with Esc and the fail mark shows. Audio arrives faster than it plays, so the cut comes before that much has been heard; the log's "after ... ms of sound" says how much played. A value under 250 cuts before the first sound. It holds for every answer of that launch, so a shorter answer is not cut.
- `-UmiChatFolder <folder>` keeps the chat in `chat.json` in that folder instead of Umi's folder in Application Support. Without it, a Debug run reads, shows, sends to the brain and can clear the real chat saved on this Mac, so every proof run passes it, with a folder of its own.
- `-UmiNoClaudeKey YES` acts as if the build held no API key: Claude answers through `claude` only. Nothing in `.env` or the build changes.
- `-UmiFailClaudeAPI YES` makes every API call fail before any text, without sending it: the log shows the fallback line and the CLI answers the same question.
- `-UmiSpeechFile <path>` also writes what Umi spoke to that WAV file: exactly the sound that played during that launch, every spoken line in order, each ending where a cut stopped it.

```sh
open "build/Build/Products/Debug/Umi Dev.app" --args -UmiHoldFile "$PWD/question.wav" -UmiScreenImage "$PWD/screen.jpg" -UmiChatFolder "$PWD/proof-chat"
```

In the Debug build, each time the Brain page's check answers, the log lists every Brain option (chosen, enabled, hint), and each time the Permissions page checks, the log lists the three rows' states.

Read the app's log with `/usr/bin/log show --last 1m --style compact --predicate 'subsystem == "io.github.adityalingwal.umi.dev"'`.

## Check

```sh
./scripts/check
```

It runs every local check and stops at the first failure:

1. The Team ID from `Local.xcconfig` appears in no tracked file.
2. No `swiftlint:disable` in any tracked Swift file.
3. SwiftLint with `--strict` (rules in `.swiftlint.yml`).
4. The Debug build.
5. The tests (`xcodebuild test`).
