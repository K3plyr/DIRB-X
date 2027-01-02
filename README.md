<img width="100%" height="270" alt="banner" src="https://github.com/K3plyr/DIRB-X/blob/main/Banner.jpg" />

# DIRB-X

A menu-driven web directory enumeration script for **Termux**, made for beginners learning web-security reconnaissance. It wraps [DIRB](https://dirb.sourceforge.net/) and [Gobuster](https://github.com/OJ/gobuster), so you don't have to memorise their flags.

> ⚠️ **Only scan systems you own or have written permission to test.** Unauthorised scanning may be illegal.

## Features

- Two engines: **DIRB** (slower, scans inside folders it finds) or **Gobuster** (quicker, one level)
- Target validation (`https://` is added if you type only a domain)
- DIRB's bundled wordlists, or your own
- Pick one, several or all file extensions, or add custom ones
- Request delay, plus thread count for Gobuster
- Optional report saved to `output/`
- Works even if your shell is zsh or fish

## Requirements

- Android with [Termux](https://github.com/termux/termux-app)
- Internet connection for setup

## Installation

```bash
pkg update && pkg install git -y
git clone https://github.com/K3plyr/dirb-x.git
cd dirb-x
sh setup.sh
```

`setup.sh` installs DIRB, Go and Git if missing, builds Gobuster and checks the wordlists.

## Usage

```bash
./scan.sh
```

| Step | Menu | What you choose |
|------|------|-----------------|
| 1 | Engine | DIRB or Gobuster |
| 2 | Target | Domain or URL |
| 3 | Wordlist | Press Enter for `common.txt` |
| 4 | Extensions | None, some, all or custom |
| 5 | Timing | Delay (and threads for Gobuster) |
| 6 | Output | Save a report or not |

Finally, type `YES` to confirm you are authorised.

**Tip:** every extension adds more requests. Start with none or one or two.

## Practice safely

Use a lab you run yourself, such as [DVWA](https://github.com/digininja/DVWA) or [OWASP Juice Shop](https://github.com/juice-shop/juice-shop).

## Screenshots
<img width="1080" height="1493" alt="installer" src="https://github.com/user-attachments/assets/9c7314c7-c50e-428f-a2f4-4058b641ee44" />
<img width="1080" height="1356" alt="scanner" src="https://github.com/user-attachments/assets/cb9b9a2a-2df2-40ea-b547-f73f5c656138" />


## Project structure

```
dirb-x/
├── setup.sh    # installs dependencies
├── scan.sh     # interactive scanner
├── README.md
└── LICENSE
```

## Disclaimer

This project is for education and authorised testing. You are responsible for how you use it.

## License

Released under the [MIT License](LICENSE). DIRB and Gobuster are separate projects with their own licenses.
