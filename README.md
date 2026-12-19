# 맥에서 뉴럴엔진까지 쓰는 Qwen4

[English](README.en.md) · [에이전트 설치 가이드](AGENTS.md) · [벤치마크](docs/BENCHMARKS.md) · [동작 원리](docs/HOW-IT-WORKS.md)

내 맥 안에서 돌아가는 AI 채팅 서버를 **명령 한 줄**로 설치합니다.
ChatGPT처럼 대화하고 코딩 도구에도 연결할 수 있으며, 대화는 인터넷이 아니라 내 맥에서 처리됩니다.

```sh
curl -fsSL https://raw.githubusercontent.com/steve-8000/qwen4-mac-ane/main/install.sh | bash
```

## 이게 무엇인가요?

| 이름 | 쉽게 말하면 |
|---|---|
| **Qwen4** | AI 모델(두뇌)입니다. Qwen4-35B-A3B를 4bit로 줄인 무검열 버전을 씁니다. |
| **Splash** | 맥에서 AI 모델을 실행하는 프로그램(엔진)입니다. |
| **뉴럴엔진** | Apple silicon(M 시리즈) 칩 안에 GPU와 따로 들어 있는 AI 전용 부품입니다. |

원래 Splash는 Qwen4를 GPU 혼자 계산합니다. 이 프로젝트는 Splash를 고쳐서 **GPU와 뉴럴엔진이 일을 나눠 하도록** 만들었습니다.
그래서 긴 글이나 긴 대화를 읽는 속도가 GPU만 쓸 때보다 **약 18% 빠릅니다.**

## 내 맥에서 되나요?

화면 왼쪽 위 사과 모양 메뉴 → **이 Mac에 관하여**에서 확인하세요.

| 항목 | 필요 조건 |
|---|---|
| 칩 | Apple M1 이상 (Intel 맥은 안 됩니다) |
| 메모리 | **48GB 이상** (64GB에서 테스트했습니다) |
| macOS | 26.4 이상 |
| 저장 공간 | 45GB 이상 비어 있어야 합니다 (모델 파일이 36GB) |

Xcode, Homebrew, Python은 필요 없고, 관리자 암호(sudo)도 묻지 않습니다.

> 테스트는 M4 Max 64GB 맥에서만 했습니다. 다른 칩이나 48GB 맥에서도 설치는 되도록 만들었지만 직접 확인하지는 못했습니다.

## 설치하기

1. **터미널을 엽니다.** `⌘ + Space`를 누르고 "터미널"을 입력한 뒤 Enter.
2. **아래 명령을 붙여 넣고 Enter를 누릅니다.**
   ```sh
   curl -fsSL https://raw.githubusercontent.com/steve-8000/qwen4-mac-ane/main/install.sh | bash
   ```
3. **기다립니다.** 마지막에 `==> Done`이 보이면 끝입니다.

설치 프로그램이 알아서 하는 일:

- 맥이 조건에 맞는지 확인합니다.
- 실행 엔진(147MB)을 받아 `~/.qwen4-ane` 폴더에 설치합니다.
- AI 모델(36GB)을 Hugging Face에서 받습니다.
- 맥에 로그인하면 저절로 켜지는 서비스로 등록합니다.
- 서버를 켜고 AI에게 질문 하나를 보내 제대로 답하는지 확인합니다.

**걸리는 시간**은 대부분 모델 다운로드입니다. 인터넷이 100Mbps면 약 50분, 1Gbps면 약 5분입니다.
중간에 끊겨도 같은 명령을 다시 실행하면 받던 곳부터 이어서 받습니다.

### AI 에이전트에게 맡기기

Claude Code, Codex, Cursor 같은 코딩 에이전트를 쓰고 있다면 아래 문장을 그대로 붙여 넣으세요.
에이전트가 [AGENTS.md](AGENTS.md)를 읽고 점검, 설치, 확인까지 대신 해 줍니다.

> 이 맥에 https://github.com/steve-8000/qwen4-mac-ane/blob/main/AGENTS.md 를 따라 뉴럴엔진 Qwen4를 설치하고 결과를 알려줘.

## 써 보기

설치가 끝나면 터미널에서 바로 확인할 수 있습니다.

```sh
~/.local/bin/qwen4-ane test
```

`reply:` 다음에 AI의 답이 나오면 정상입니다.

### 다른 앱에 연결하기

OpenAI API를 쓸 수 있는 앱(채팅 앱, 코딩 도구, 직접 만든 프로그램)이라면 설정에 아래 세 가지를 넣으면 됩니다.

| 설정 칸 | 넣을 값 |
|---|---|
| Base URL (API 주소) | `http://127.0.0.1:8088/v1` |
| 모델 이름 | `qwen4` |
| API 키 | 필요 없습니다. 빈칸을 허용하지 않는 앱은 아무 글자나 넣으세요 (예: `none`) |

Python에서 쓰는 예:

```python
from openai import OpenAI

client = OpenAI(base_url="http://127.0.0.1:8088/v1", api_key="none")
reply = client.chat.completions.create(model="qwen4", messages=[{"role": "user", "content": "안녕! 자기소개 해 줘"}])
print(reply.choices[0].message.content)
```

## 켜고 끄기

| 하고 싶은 일 | 명령 |
|---|---|
| 지금 켜져 있는지 보기 | `qwen4-ane status` |
| 답이 잘 나오는지 시험 | `qwen4-ane test` |
| 끄기 (메모리 돌려받기) | `qwen4-ane stop` |
| 켜기 | `qwen4-ane start` |
| 다시 켜기 (설정을 바꾼 뒤) | `qwen4-ane restart` |
| 실행 기록 보기 | `qwen4-ane logs` (나갈 때는 `Ctrl + C`) |

`qwen4-ane: command not found`가 나오면 앞에 `~/.local/bin/`을 붙여 실행하거나, 아래 명령을 한 번 실행하고 터미널을 새로 여세요.

```sh
echo 'export PATH="$HOME/.local/bin:$PATH"' >> ~/.zshrc
```

`qwen4-ane status`에 `Neural Engine projection split ...`이 보이면 뉴럴엔진을 같이 쓰고 있는 것입니다.
`projections alone: ...`이 보이면 그 이유 때문에 GPU만 쓰고 있는 것이고, 서버는 그래도 정상으로 동작합니다.

## 얼마나 빠른가요?

M4 Max 64GB 맥에서 같은 엔진으로 뉴럴엔진을 끄고 켜며 측정했습니다. 숫자가 클수록 빠릅니다.

| 읽은 글의 길이 | GPU만 | GPU + 뉴럴엔진 | 차이 |
|---|---:|---:|---:|
| 짧은 글 (약 2천 토큰) | 1,524 tok/s | 1,785 tok/s | +17% |
| 중간 글 (약 7천 토큰) | 1,859 tok/s | 2,209 tok/s | +19% |
| 긴 글 (약 2만 9천 토큰) | 1,780 tok/s | 2,092 tok/s | +18% |

- 약 2만 9천 토큰짜리 글을 읽는 시간이 16.0초에서 13.7초로 줄었습니다.
- 답을 쓰는 속도는 초당 130~150 토큰입니다.
- 같은 대화를 이어 가면 앞부분을 다시 읽지 않습니다. 1만 6천 토큰 대화의 다음 질문은 0.07초 만에 읽었습니다.
- 품질도 확인했습니다. 9만 토큰 문서 한가운데 숨긴 정보도 찾아냈고, 답변 차이는 GPU만 쓸 때 실행마다 달라지는 정도와 같았습니다.

측정 방법과 전체 결과는 [벤치마크 문서](docs/BENCHMARKS.md)에 있습니다. 내 맥에서 직접 재 보려면:

```sh
curl -fsSLo /tmp/prefill.py https://raw.githubusercontent.com/steve-8000/qwen4-mac-ane/main/bench/prefill.py
~/.qwen4-ane/engine/current/python/bin/python3 /tmp/prefill.py --tokens 8000 32000
```

## 설정 바꾸기

설정은 `~/.qwen4-ane/config.env` 파일에 있습니다. 텍스트 편집기로 고친 뒤 `qwen4-ane restart`를 실행하세요.

| 설정 | 기본값 | 뜻 |
|---|---|---|
| `QWEN4_PORT` | `8088` | 서버 주소의 포트 번호. 다른 프로그램이 8088을 쓰고 있으면 바꾸세요. |
| `QWEN4_MAX_MEMORY` | 64GB 맥은 `34G` | AI가 쓸 수 있는 메모리의 최대치 |
| `QWEN4_CONTEXT` | 64GB 이상 맥은 `500000` | 한 번에 기억하는 대화 길이(토큰). 비워 두면 자동으로 정합니다. |
| `QWEN4_ANE_SHARE` | `0.56` | 뉴럴엔진이 맡는 일의 비율. `0`으로 하면 GPU만 씁니다. |
| `QWEN4_LORA` | `on` | 한국어 등 다국어 답변을 보정하는 추가 학습(LoRA) 사용 여부 |

설치할 때 정할 수도 있습니다. 예를 들어 포트를 8090으로 설치하려면:

```sh
curl -fsSL https://raw.githubusercontent.com/steve-8000/qwen4-mac-ane/main/install.sh | QWEN4_PORT=8090 bash
```

## 지우기

```sh
curl -fsSL https://raw.githubusercontent.com/steve-8000/qwen4-mac-ane/main/uninstall.sh | bash
```

서비스와 프로그램은 지워지지만, 받은 모델 파일(약 37GB)은 다시 설치할 때를 위해 남겨 둡니다.
모델 파일까지 지우려면 이렇게 실행하세요.

```sh
curl -fsSL https://raw.githubusercontent.com/steve-8000/qwen4-mac-ane/main/uninstall.sh | bash -s -- --purge-models
```

## 자주 묻는 질문

**맥을 껐다 켜면 다시 설치해야 하나요?**
아니요. 로그인하면 서버가 저절로 켜집니다.

**켜 두면 메모리를 계속 쓰나요?**
네. 켜져 있는 동안 20GB가 넘는 메모리를 계속 차지합니다(64GB 맥 기본 설정의 최대치는 34GB). 다른 큰 작업을 할 때는 `qwen4-ane stop`으로 끄세요.

**다른 컴퓨터나 인터넷에서 접속할 수 있나요?**
아니요. 서버는 이 맥 안(`127.0.0.1`)에서 오는 접속만 받습니다.

**뉴럴엔진을 쓰면 답이 달라지나요?**
뉴럴엔진 쪽 계산은 조금 덜 정밀한 방식(int8)으로 하지만, 시험해 보니 답의 품질 차이는 보이지 않았습니다.
뉴럴엔진에서 문제가 생기면 그 부분을 GPU로 다시 계산하고, 그 뒤로는 GPU만 씁니다.

## 문제가 생기면

| 보이는 메시지 | 해결 방법 |
|---|---|
| `port 8088 is in use` | 다른 프로그램이 8088을 쓰고 있습니다. `QWEN4_PORT=8090`으로 설치하세요. |
| `48 GB of memory or more is needed` | 메모리가 부족한 맥입니다. 그래도 해 보려면 `QWEN4_FORCE=1`을 붙여 설치하세요(작은 설정으로 시도). |
| `45 GB of free disk is needed` | 저장 공간을 비운 뒤 다시 설치하세요. |
| `a download failed` | 같은 설치 명령을 다시 실행하면 이어서 받습니다. |
| 켜지자마자 꺼지고 `not enough free memory` | 큰 앱을 닫거나 `QWEN4_MAX_MEMORY`를 낮춘 뒤 `qwen4-ane start`. |
| `qwen4-ane: command not found` | `~/.local/bin/qwen4-ane`으로 실행하세요. |

그래도 안 되면 `tail -n 30 ~/.qwen4-ane/logs/server.log` 결과를 [Issues](https://github.com/steve-8000/qwen4-mac-ane/issues)에 올려 주세요.

## 설치되는 위치

| 위치 | 내용 |
|---|---|
| `~/.qwen4-ane/` | 실행 엔진, 모델 연결, 설정(`config.env`), 실행 기록(`logs/`) |
| `~/.local/bin/qwen4-ane` | 켜고 끄는 명령 |
| `~/Library/LaunchAgents/io.github.steve-8000.qwen4-ane.plist` | 로그인할 때 서버를 켜는 서비스 등록 파일 |
| `~/.cache/huggingface/` | 받은 모델 파일 |

## 모델 사용 주의

[`dsif2012/Qwen4-35B-A3B-Uncensored-oQ4e-mtp`](https://huggingface.co/dsif2012/Qwen4-35B-A3B-Uncensored-oQ4e-mtp)는
거절 기능을 없앤 **무검열 모델**이라 원래 모델이 거절하는 요청에도 답합니다.
어떻게 쓰는지, 법과 [Qwen 라이선스](https://huggingface.co/Qwen/Qwen4-35B-A3B/blob/main/LICENSE)를 지키는지,
다른 사람에게 쓰게 할 때 안전장치를 두는지는 **사용자 책임**입니다.

함께 받는 파일: [`Qwen/Qwen4-35B-A3B`](https://huggingface.co/Qwen/Qwen4-35B-A3B)의 토크나이저,
답을 더 빨리 쓰게 돕는 보조 모델 [`incoai/Qwen4-35B-A3B-DFlash2`](https://huggingface.co/incoai/Qwen4-35B-A3B-DFlash2),
다국어 보정 [`LPFchan/Qwen4-35B-A3B-Multilingual-Fix-LoRA`](https://huggingface.co/LPFchan/Qwen4-35B-A3B-Multilingual-Fix-LoRA).
모두 Apache-2.0 라이선스입니다.

## 만든 곳과 라이선스

실행 엔진은 incoai의 [Splash](https://github.com/incoai/splash)(Apache-2.0)를 고친 것이고, 고친 소스는
[`steve-8000/splash`의 `qwen4-ane` 브랜치](https://github.com/steve-8000/splash/tree/qwen4-ane)에 있습니다.
어떻게 고쳤는지는 [동작 원리](docs/HOW-IT-WORKS.md)에 정리했습니다.
이 저장소의 스크립트와 문서는 Apache-2.0입니다([NOTICE](NOTICE)). incoai, Qwen, Apple과는 관계없는 개인 프로젝트입니다.
