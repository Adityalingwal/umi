# Umi

A voice-first buddy for your Mac.

Hold a key, ask out loud about whatever is on your screen, and Umi answers by voice. It can point at the button you need, mark parts of the screen, draw a diagram or a 3D model while it explains, read the file or page you are looking at, and take a bigger task off your hands as a background job.

Umi is inspired by HeyClicky. It is a native macOS app written in Swift and SwiftUI. It is under active development and not released yet; for now you build it from source.

## What it does

**Talk to your screen**
- Hold Left Option and ask. Umi sees the screen, hears the question and answers by voice. Press Esc to stop it.
- Press Command twice to type a question instead.
- While you hold the key, move the pointer over the part of the screen you mean. It leaves a soft trail, and Umi gets it with the question.
- Follow-up questions work: Umi keeps the conversation.

**Point and mark**
- Umi points at the control it is talking about, with a short label.
- One answer can mark several things: a ring, a box around an area, a line under text, an arrow for a drag, or a free shape.
- It can teach a task one step at a time. A mark stays until you click.

**Draw while it explains**
- Diagrams and drawings appear on a board step by step, in time with the voice. Ask for a change and it updates the drawing.
- 3D models that explain something are built in the background and played with the voice.
- Drawings and models are kept in the chat and can be replayed.

**Read and look things up**
- Drop or paste a file or picture into the chat and ask about it.
- Say "this PDF" or "this page" and Umi reads the document in the front window.
- Quick web lookups are answered in seconds, with sources.

**Background jobs**
- A bigger request, such as research or a written report, becomes a job that runs while you keep working.
- You can see its steps, tell it more, ask how far it is, or stop it, by voice or by click.
- It writes a report, with tables as CSV and charts as SVG beside it. When it is done, Umi tells you.
- If the internet drops or Umi quits, the job carries on from where it stopped.

**Chats and memory**
- Umi lives in the notch. Hover it for the chat panel, or open the full chat window.
- All your chats are saved. You can search, pin or archive them, and each chat gets a short name on its own.
- Come back after 30 minutes and Umi starts a fresh chat.
- Optional next-step suggestions under an answer.
- Memory: tell Umi to remember something and it will. You can ask what it remembers, or tell it to forget something. If it wants to remember something on its own, it asks you first.

**Your choice of model**
- Claude, through your own Claude Code subscription or with a Claude API key.
- Codex, through your own ChatGPT subscription.
- Settings has the permissions, the model, the talk and typing keys, and the microphone.

## In progress

- Jobs that work in your own signed-in browser.
- Umi using a Mac app for you when you ask.
- Hands-free talk, without holding a key.

## How it is built

- **Stack:** Swift 6, SwiftUI and AppKit. ScreenCaptureKit for the screen, AVFoundation for audio, WebKit for the drawing board, SQLite through GRDB (with full-text search) for chats and memory.
- **Voice:** Deepgram, streaming speech-to-text while you talk and text-to-speech for the answer.
- **Models:** the Claude API, the Claude Code CLI, and Codex.
- **Layout:** one folder per feature in `Umi/Features/`: Voice, Screen, Brain, Turn, Pointing, Board, Conversation, Home, Jobs, Memory and Settings.

The work is planned in public, in [GitHub issues](https://github.com/Adityalingwal/umi/issues). A bigger feature starts as a spec (the parent issue) and is split into small tickets, one pull request each. Unknown technology gets a throwaway prototype first. Coding agents write the code; each ticket is proven on the running app and the code is reviewed by a second model before it merges. The working rules are in [AGENTS.md](AGENTS.md).

## Privacy

Umi sends what it needs to the services it uses: a picture of your screen and your question to the model you picked (Claude or Codex), and your voice to Deepgram. Chats, memory and jobs are kept on your Mac.

## Run it yourself

You need macOS 26, Xcode, an Apple Development certificate, a Deepgram API key, and Claude Code or Codex signed in. A Claude API key is optional.

Setup, build, signing and checks are in [docs/build-and-run.md](docs/build-and-run.md).

## Credits

- [GRDB.swift](https://github.com/groue/GRDB.swift) for the SQLite store.
- [three.js](https://threejs.org) for the 3D models (bundled, with its license in `Umi/Resources/three`).

## License

MIT, see [LICENSE](LICENSE).
