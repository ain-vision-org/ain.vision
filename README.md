# Ain (عين)

Ain is a computer vision project built as part of the DEPI AI & ML track.

> 🚧 Work in progress — project description, architecture, and results will be added as development continues.

## What it is

A Flutter app for blind and low-vision people in Egypt: two big buttons: «شوف» (camera) and «اتكلم» (voice assistant, Egyptian Arabic).
Our own YOLO model recognizes Egyptian money on the phone with no internet; reading, describing and free questions go
through our server to ready-made services (Gemini, speech-to-text, text-to-speech). Reminders work offline.

تطبيق للمكفوفين وضعاف البصر في مصر: زرارين: «شوف» (الكاميرا) و«اتكلم» (مساعد صوتي بالعامية المصرية).

## Documentation

- [`CLAUDE.md`](CLAUDE.md) — project rules for Claude Code
- [`docs/PLAN.md`](docs/PLAN.md) — milestones and tasks (T01–T30) with status
- [`docs/WORKFLOW.md`](docs/WORKFLOW.md) — how each task is run with Claude Code
- [`docs/ENVIRONMENT.md`](docs/ENVIRONMENT.md) — environment, accounts and keys
- [`docs/analysis/`](docs/analysis/00-README.md) — full analysis: decisions, requirements, use cases, architecture, testing

## Project structure

```
ain.vision/
├── app/           # Flutter app (Android first) — T02
├── server/        # Python (FastAPI) server — holds the API keys — T04
├── model/         # Data scripts, Colab training notebook, evaluation — T05/T06
├── voice/         # Script that generates the saved voice phrases — T08
├── scripts/       # Repo checks (run in CI)
├── docs/          # Plan, workflow, environment and analysis
├── .claude/       # Claude Code: SessionStart hook, /task command, reviewer agent
├── .github/       # GitHub Actions (CI)
├── .flutter-version  # The pinned Flutter version (single source)
└── README.md
```

`data/` (datasets) and training weights (`*.pt`) are never tracked by git. Only the final TFLite model goes in `app/assets/model/`.

## Getting started

All work runs in Claude Code on the web ([claude.ai/code](https://claude.ai/code)) on the repo
`ain-vision-org/ain.vision`; nothing is installed on a personal computer. See [`docs/WORKFLOW.md`](docs/WORKFLOW.md).
In a cloud session the SessionStart hook installs the Flutter version in `.flutter-version` automatically.

```bash
git clone https://github.com/ain-vision-org/ain.vision.git
cd ain.vision
python3 scripts/check_repo.py && pytest scripts/tests   # repo checks
```

Each folder's README lists its own commands.

## Team

- [Mohamed Zaky](https://github.com/mohamedazaky)
