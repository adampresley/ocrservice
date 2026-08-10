# OCR Service

This is a service written in C3 (c3lang) which provides OCR/text extraction services from image files. 

```mermaid
sequenceDiagram
    client->>+ocrservice: Send request
    par Handle Client
        ocrservice->>ocrservice: Read header
        ocrservice->>ocrservice: Read body bytes. Write to temp file
        ocrservice->>+leptonitca: Open file handle
        leptonitca->>-ocrservice: Return file handle 
        ocrservice->>+tesseract: detect languages
        tesseract->>-ocrservice: Return detected languages and confidences
        ocrservice->>ocrservice: Delete temp file 
        ocrservice->>-client: Write response to client 
    end
```

This service starts a TCP server on port `3002` and can service up to MAX_THREADS threads. It uses Tesseract and Leptonica for OCR text extraction.

## I/O Formats

The service is a simple, TCP server that accepts single, short-lived client connections. Each client sends a single command with information about the languages to detect, and the file contents.

### Input

The format for a command starts with a colon-delimited header line, ending with a newline. Then it is followed by a body of bytes which is the file to process.

```
<trace id>:<languager list>:<extension>:<num bytes>\n
<body bytes>
```

- **Trace ID** - A trace/context ID for log tracing 
- **Language list** - Plus-delimited language code list of languages to try when extracted. Language codes are Tesseract language codes: https://tesseract-ocr.github.io/tessdoc/Data-Files-in-different-versions.html
- **Extension** - Extension of the file. eg. _.jpeg_, _.png_
- **Num bytes** - The number of bytes expected to be present in the body. This governed by the environment variable MAX_REQUEST_BYTES

**Body bytes** is the raw bytes of the file to process.

### Output

The format for the response is a single line, colon-delimited output.

`<trace id>:<file name>:<language list>:<confidence>:<extracted text>`

- **Trace ID** - A trace/context ID for log tracing 
- **File name** - Path and name of the temporary file used during extraction
- **Language list** - Plus-delimited language code list of languages tried when extracting. Language codes are Tesseract language codes: https://tesseract-ocr.github.io/tessdoc/Data-Files-in-different-versions.html
- **Confidence** - A confidence level between 0 and 100
- **Extracted text** - The extracted text contents. Text contents can contain line feeds and breaks, so ensure you read to the end of file

