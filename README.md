# SOVEREIGN RELAY
![Lazarus Supported](https://img.shields.io/badge/Lazarus-Supported-blue.svg)
![FPC Supported](https://img.shields.io/badge/FPC-Supported-yellow.svg)
![BGRABitmap](https://img.shields.io/badge/Dependency-BGRABitmap-brightgreen.svg)


> **Imperial Command Console** — A 2D retro-futuristic space grand-strategy simulation centered on subspace communication latency, relay network engineering, modular ship design, and galactic politics.

Built natively for Windows (32-bit) using **Free Pascal / Lazarus**, **BGRABitmap**, **SQLite3**, and **BASS Audio**.



## Overview

In **Sovereign Relay**, distance is your greatest adversary. Orders sent to frontier star systems and fleets do not arrive instantaneously—they travel through your **Subspace Relay Network**. Expand your relay coverage to minimize command latency (`T-0 SYNC`), manage sector governors and executive directives, design custom warships on a 2D engineering grid, and leverage political capital in the Galactic Senate.



## Key Features

- **Subspace Latency & Relay Network**  
  Dynamic shortest-path latency calculation across subspace lanes and wireless relay backbones. Deploy, repair, or covertly spoof hostile relay nodes to control information flow.
- **Tactical Sector Radar**  
  Custom-rendered 2D polar radar with smooth pan/zoom, live sweep animation, relay coverage rings, fleet transit vectors, and real-time latency telemetry.
- **Telemetry Inbox**  
  Delayed subspace dispatches categorized by severity (`CRIT`, `CBT`, `RLY`, `GOV`) with quick-locate camera jumps and read/archive management.
- **Sector Governance & Covert Ops**  
  Appoint, audit, commend, or purge sector governors; issue Executive Directives with ideology affinity; fund proxy dissidents or disrupt rival relay infrastructure.
- **2D Engineering Blueprint Bay**  
  Grid-based modular ship designer with component rotation, power/thermal/thrust-to-mass validation, live ghost placement preview, and combat rating telemetry.
- **Galactic Senate & Tech Matrix**  
  Commit political Leverage to sway galactic resolutions and research multi-tier technology branches to unlock hulls, modules, and Quantum Relays.
- **Full SQLite3 Persistence**  
  Transactional save/load system with turn-by-turn history snapshots and JSON-driven static game data.



## Tech Stack

| Component | Technology |
| :--- | :--- |
| **Language & IDE** | Free Pascal (`{$mode objfpc}{$H+}`) / Lazarus IDE |
| **2D Rendering** | [BGRABitmap](https://github.com/bgrabitmap/bgrabitmap) (Procedural HUD, Radar & CAD Grid) |
| **Database** | SQLite3 (`SQLDBLaz` + `sqlite3.dll`) |
| **Audio Engine** | BASS Audio Library (`bass.dll` + `bass.pas`) |
| **Data Config** | JSON (`fpjson` / `jsonparser`) |
| **Target Platform** | Windows 32-bit (`win32` / `i386`) |

## License

This project is licensed under the GNU General Public License v3.0 — see the [LICENSE](LICENSE) file for details.  
*(Note: `BASS` audio library is subject to its own licensing terms by Un4seen Developments.)*



