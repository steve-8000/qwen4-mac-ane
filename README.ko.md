# 맥에서 뉴럴엔진으로 돌리는 Qwen4

[English](README.md) · [에이전트 설치 가이드](AGENTS.md) · [벤치마크](docs/BENCHMARKS.md) · [동작 원리](docs/HOW-IT-WORKS.md)

명령 한 줄로 **Qwen4-35B-A3B**(무검열, 4bit)를 Apple silicon 맥의 로컬 OpenAI 호환 서버로 설치합니다.
엔진은 [Splash](https://github.com/incoai/splash)이고, 프롬프트 처리(prefill)의 일부를 GPU 옆의 **Apple 뉴럴엔진**에서
함께 돌리도록 고친 버전입니다. 프롬프트를 GPU만 쓸 때보다 **약 18% 빠르게** 읽습니다.

```sh
curl -fsSL https://raw.githubusercontent.com/steve-8000/qwen4-mac-ane/main/install.sh | bash
```

## 결과

Apple M4 Max, 64GB. 같은 엔진에서 뉴럴엔진을 끄고 켠 prefill 속도입니다.

| 프롬프트 | GPU만 | GPU + 뉴럴엔진 |
|---|---:|---:|
| 8K (7.4K 토큰) | 1,859 tok/s | 2,209 tok/s |
| 32K (28.6K 토큰) | 1,780 tok/s | 2,092 tok/s |

답변 생성(decode)은 130–150 tok/s이고, 같은 16K 프롬프트를 다시 보내면 캐시에서 68ms 만에 처리합니다.
품질도 유지됩니다. 6K, 30K, 90K 토큰 문서 중간에 숨긴 정보를 모두 찾았고, greedy 답변이 GPU 전용 엔진과 달라지는
정도는 GPU 전용 엔진이 실행마다 달라지는 정도와 같았습니다. 측정 방법과 전체 수치는 [docs/BENCHMARKS.md](docs/BENCHMARKS.md)에 있습니다.

## 필요한 것

| | |
|---|---|
| 맥 | Apple silicon(M1 이상). M4 Max에서만 테스트했습니다. |
| 메모리 | 48GB 이상, 64GB에서 테스트. 모델만 약 24GB를 씁니다. |
| macOS | 26.4 이상 |
| 디스크 | 여유 공간 약 45GB(모델 파일 36GB, 한 번만 받음) |
| 그 밖 | 인터넷. Xcode, Homebrew, Python, sudo는 필요 없습니다. |

## 설치

터미널에서 위 명령을 실행하면 다음을 차례로 합니다.

1. 맥을 확인합니다(칩, macOS 버전, 메모리, 디스크).
2. 이 저장소 릴리스의 Splash 엔진(147MB)을 받아 체크섬을 확인하고 `~/.qwen4-ane`에 설치합니다.
3. 모델, 토크나이저, draft 모델, LoRA를 Hugging Face에서 고정된 리비전으로 `~/.cache/huggingface`에 받습니다.
   중간에 끊기면 같은 명령을 다시 실행하면 이어서 받습니다.
4. 로그인할 때 켜지고 죽으면 다시 켜지는 launchd 서비스를 등록합니다.
5. 서버를 켜고 답변 하나를 받아 확인합니다.

시간은 대부분 36GB 다운로드에 듭니다. 첫 시작은 1분 정도 걸립니다.

모델 파일이 이미 있으면 `QWEN4_WEIGHTS_DIR=/모델/폴더` 를 앞에 붙여 다운로드를 건너뛸 수 있습니다.

### AI 에이전트로 설치하기

Claude Code, Codex, Cursor, omp 같은 코딩 에이전트에게 다음을 그대로 붙여 넣으세요.

> 이 맥에 https://github.com/steve-8000/qwen4-mac-ane/blob/main/AGENTS.md 를 따라 뉴럴엔진 Qwen4를 설치하고 결과를 알려줘.

[AGENTS.md](AGENTS.md)에 에이전트가 할 점검, 실행할 명령, 확인 방법, 단계가 실패했을 때의 대응이 들어 있습니다.

## 사용법

Base URL `http://127.0.0.1:8088/v1`, 모델 이름 `qwen4`, API 키는 없습니다.

```sh
curl http://127.0.0.1:8088/v1/chat/completions -H 'Content-Type: application/json' \
  -d '{"model":"qwen4","messages":[{"role":"user","content":"안녕!"}]}'
```

```python
from openai import OpenAI

client = OpenAI(base_url="http://127.0.0.1:8088/v1", api_key="none")
reply = client.chat.completions.create(model="qwen4", messages=[{"role": "user", "content": "안녕!"}])
print(reply.choices[0].message.content)
```

OpenAI 호환 클라이언트라면 base URL과 모델 이름만 바꾸면 됩니다. Tool call이 되고, reasoning effort는 요청에서 따로
지정하지 않으면 low입니다.

## 서비스 제어

```sh
qwen4-ane status     # 실행 중인지, 뉴럴엔진 분할이 켜졌는지
qwen4-ane test       # 짧은 답변 하나 받아 보기
qwen4-ane stop       # 메모리 반납
qwen4-ane start
qwen4-ane restart    # 설정을 바꾼 뒤
qwen4-ane logs
qwen4-ane config     # 설정 파일 위치와 내용
```

`qwen4-ane`은 `~/.local/bin`에 설치됩니다. 셸이 찾지 못하면 `PATH`에 추가하세요.

## 설정

`~/.qwen4-ane/config.env`를 고친 뒤 `qwen4-ane restart` 하면 됩니다. 설치할 때 같은 이름의 환경변수를 주면 그 값으로 설치합니다.

| 설정 | 기본값 | |
|---|---|---|
| `QWEN4_PORT` | `8088` | 127.0.0.1의 포트 |
| `QWEN4_MAX_MEMORY` | 64GB 맥 34G, 96GB 이상 48G, 48GB 맥 28G | Splash `--max-memory` |
| `QWEN4_CONTEXT` | 64GB 이상 `500000`, 그 아래는 자동 | Splash `--max-context` |
| `QWEN4_ANE_SHARE` | `0.56` | projection 입력 중 뉴럴엔진이 맡는 비율, `0`이면 GPU만 |
| `QWEN4_LORA` | `on` | 다국어 보정 LoRA |
| `QWEN4_EXTRA_ARGS` | 비어 있음 | `splash serve`에 더 줄 옵션, 예: `--allowed-host host.docker.internal` |

## 삭제

```sh
curl -fsSL https://raw.githubusercontent.com/steve-8000/qwen4-mac-ane/main/uninstall.sh | bash
```

서비스, `~/.qwen4-ane`, `qwen4-ane` 명령을 지웁니다. 받은 모델은 Hugging Face 캐시에 남습니다.
모델까지 지우려면 `bash` 뒤에 `-s -- --purge-models`를 붙이세요.

## 문제 해결

| 증상 | 해결 |
|---|---|
| `port 8088 is in use` | `QWEN4_PORT=8090`처럼 비어 있는 포트를 지정해 다시 설치합니다. |
| `48 GB of memory or more is needed` | 이 맥의 메모리로는 부족합니다. `QWEN4_FORCE=1`이면 작은 context로 시도합니다. |
| `a download failed` | 설치 명령을 다시 실행하면 이어서 받습니다. |
| 시작하자마자 `not enough free memory`로 꺼짐 | 큰 앱을 닫거나 `QWEN4_MAX_MEMORY`를 낮춘 뒤 `qwen4-ane start`. |
| `status`에 `projections alone: ...` | 표시된 이유로 뉴럴엔진을 쓰지 못하는 상태입니다. 서버는 GPU로 정상 동작합니다. |
| `qwen4-ane: command not found` | `~/.local/bin/qwen4-ane`으로 실행하거나 `~/.local/bin`을 `PATH`에 추가합니다. |

## 설치되는 것

| 경로 | |
|---|---|
| `~/.qwen4-ane/engine/` | 자체 Python을 포함한 Splash 런타임 |
| `~/.qwen4-ane/model/` | Hugging Face 캐시의 모델 파일 링크 |
| `~/.qwen4-ane/config.env`, `bin/serve`, `logs/server.log` | 설정, 시작 스크립트, 로그 |
| `~/.local/bin/qwen4-ane` | 제어 명령 |
| `~/Library/LaunchAgents/io.github.steve-8000.qwen4-ane.plist` | 서비스 |

## 모델에 대해

[`dsif2012/Qwen4-35B-A3B-Uncensored-oQ4e-mtp`](https://huggingface.co/dsif2012/Qwen4-35B-A3B-Uncensored-oQ4e-mtp)는
거부 동작을 제거한 Qwen4-35B-A3B의 4bit 빌드입니다. **원본 모델이 거절하는 요청에도 답합니다. 사용 방식, 법과
[Qwen 라이선스](https://huggingface.co/Qwen/Qwen4-35B-A3B/blob/main/LICENSE) 준수, 다른 사람이 쓰게 할 때의 안전장치는
사용자 책임입니다.**

함께 받는 것: [`Qwen/Qwen4-35B-A3B`](https://huggingface.co/Qwen/Qwen4-35B-A3B)의 토크나이저,
speculative decoding용 draft [`incoai/Qwen4-35B-A3B-DFlash2`](https://huggingface.co/incoai/Qwen4-35B-A3B-DFlash2),
LoRA [`LPFchan/Qwen4-35B-A3B-Multilingual-Fix-LoRA`](https://huggingface.co/LPFchan/Qwen4-35B-A3B-Multilingual-Fix-LoRA).
모두 Apache-2.0입니다.

## 출처와 라이선스

엔진은 incoai의 [Splash](https://github.com/incoai/splash)(Apache-2.0)이고, 고친 내용은
[`steve-8000/splash@qwen4-ane`](https://github.com/steve-8000/splash/tree/qwen4-ane)에 있습니다. 이 저장소의
스크립트와 문서는 Apache-2.0입니다([NOTICE](NOTICE)). incoai, Qwen, Apple과 관계없는 개인 프로젝트입니다.
