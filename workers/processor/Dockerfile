FROM node:20-bookworm-slim

ENV NODE_ENV=production \
    WHISPER_PATH=/usr/local/bin/whisper \
    WHISPER_MODEL=/models/ggml-base.en.bin \
    PLAYWRIGHT_BROWSERS_PATH=/ms-playwright \
    PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1

RUN apt-get update \
  && apt-get install -y --no-install-recommends \
    build-essential \
    ca-certificates \
    cmake \
    ffmpeg \
    git \
    python3 \
    python3-pip \
  && python3 -m pip install --break-system-packages --no-cache-dir 'scenedetect[opencv]' \
  && git clone --depth 1 https://github.com/ggerganov/whisper.cpp.git /tmp/whisper.cpp \
  && cmake -S /tmp/whisper.cpp -B /tmp/whisper.cpp/build -DWHISPER_BUILD_TESTS=OFF -DWHISPER_BUILD_EXAMPLES=ON \
  && cmake --build /tmp/whisper.cpp/build --config Release --parallel 2 \
  && install -m 0755 /tmp/whisper.cpp/build/bin/whisper-cli /usr/local/bin/whisper \
  && rm -rf /tmp/whisper.cpp \
  && apt-get purge -y --auto-remove build-essential cmake git \
  && rm -rf /var/lib/apt/lists/*

WORKDIR /app
COPY package.json package-lock.json ./
RUN npm ci --omit=dev --ignore-scripts --no-audit --no-fund \
  && npx playwright install --with-deps chromium \
  && chmod -R a+rX /ms-playwright
COPY src ./src
COPY scripts ./scripts

USER node
CMD ["node", "src/index.js"]
