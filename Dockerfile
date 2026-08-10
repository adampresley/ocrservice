ARG IMAGE_PLATFORM=linux/amd64

FROM --platform=${IMAGE_PLATFORM} alpine:3.23.3 AS builder

ARG C3_VERSION=0.8.2
ARG C3_ARCHIVE=c3-linux-musl.tar.gz

ENV PATH="/opt/c3:${PATH}"

WORKDIR /src

RUN apk add --no-cache \
      build-base \
      ca-certificates \
      curl \
      leptonica-dev \
      lld21-libs \
      llvm21-libs \
      tesseract-ocr-dev \
   && curl -fsSL "https://github.com/c3lang/c3c/releases/download/v${C3_VERSION}/${C3_ARCHIVE}" -o /tmp/c3.tar.gz \
   && mkdir -p /opt \
   && tar -xzf /tmp/c3.tar.gz -C /opt \
   && rm /tmp/c3.tar.gz \
   && c3c --version

COPY project.json ./
COPY lib ./lib
COPY src ./src

RUN c3c clean && c3c build ocrservice

FROM --platform=${IMAGE_PLATFORM} alpine:3.23.3

LABEL org.opencontainers.image.source="https://github.com/adampresley/ocrservice"

ARG TESSERACT_LANG_PACKAGES="tesseract-ocr-data-eng tesseract-ocr-data-spa tesseract-ocr-data-por tesseract-ocr-data-deu tesseract-ocr-data-ita tesseract-ocr-data-fra tesseract-ocr-data-cat tesseract-ocr-data-kor tesseract-ocr-data-chi_tra"

RUN apk add --no-cache \
      ca-certificates \
      leptonica \
      tesseract-ocr \
      ${TESSERACT_LANG_PACKAGES}

WORKDIR /app

ENV HOST=0.0.0.0
ENV PORT=3002

COPY --from=builder /src/build/ocrservice /app/ocrservice

EXPOSE 3002
ENTRYPOINT ["/app/ocrservice"]
