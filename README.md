# Ain (عين)

Ain is a computer vision project built as part of the DEPI AI & ML track.

> 🚧 Work in progress — project description, architecture, and results will be added as development continues.

## What it is

A Flutter app for blind and low-vision people in Egypt: one always-on camera and one voice assistant (Egyptian Arabic).
Our own YOLO model recognizes Egyptian money on the phone with no internet; reading, describing and free questions go
through our server to ready-made services (Gemini, speech-to-text, text-to-speech). Reminders work offline.

تطبيق للمكفوفين وضعاف البصر في مصر: كاميرا واحدة مفتوحة ومساعد صوتي واحد بالعامية المصرية.

## Documentation

- [`CLAUDE.md`](CLAUDE.md) — project rules for Claude Code
- [`docs/PLAN.md`](docs/PLAN.md) — milestones and tasks (T01–T30) with status
- [`docs/WORKFLOW.md`](docs/WORKFLOW.md) — how each task is run with Claude Code
- [`docs/ENVIRONMENT.md`](docs/ENVIRONMENT.md) — environment, accounts and keys
- [`docs/analysis/`](docs/analysis/00-README.md) — full analysis: decisions, requirements, use cases, architecture, testing

## Project structure

Planned layout (created in task T01, see `docs/PLAN.md`):

```
ain.vision/
├── app/           # Flutter app (Android first)
├── server/        # Python (FastAPI) server — holds the API keys
├── model/         # Data scripts, Colab training notebook, evaluation
├── voice/         # Script that generates the saved voice phrases
├── docs/          # Plan, workflow, environment and analysis
├── data/          # Datasets (not tracked by git)
├── models/        # Trained model weights (not tracked by git)
└── README.md
```

## Getting started

```bash
git clone https://github.com/ain-vision-org/ain.vision.git
cd ain.vision
python -m venv .venv
.venv\Scripts\activate        # Windows
# source .venv/bin/activate   # macOS / Linux
pip install -r requirements.txt
```

## Team

- [Mohamed Zaky](https://github.com/mohamedazaky)
