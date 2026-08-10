module ocrservice;

import std::core::dstring;
import std::core::mem::alloc;
import std::core::string;
import std::io;
import std::io::file;
import std::io::os;
import std::io::path;
import std::math::uuid;
import std::net;
import std::net::tcp;
import std::time;

const MAX_HEADER_BYTES = 2048;
faultdef UNEXPECTED_EOF, INVALID_HEADER, INVALID_MAX_BYTES, REQUEST_TIMEOUT;

struct RequestData {
   Allocator allocator;
   String traceID;
   String extension;
   String language;
   sz numBytes;
   String fileName;

   bool hasHeader;
   bool hasFileName;
   bool hasTempFile;

   int timeoutMs;
   Time deadline;
}

fn void RequestData.free(&self) {
   if (self.hasTempFile) {
      if (catch err = file::delete(self.fileName)) {
         log::error("[%s]: error deleting temporary OCR file '%s': %s", self.traceID, self.fileName, err);
      }
   }

   if (self.hasFileName) {
      alloc::free(self.allocator, self.fileName);
   }

   if (self.hasHeader) {
      alloc::free(self.allocator, self.traceID);
      alloc::free(self.allocator, self.language);
      alloc::free(self.allocator, self.extension);
   }
}

fn void? RequestData.init(&self, Allocator allocator, Config* config, TcpSocket* socket) {
   self.allocator = allocator;
   self.hasHeader = false;
   self.hasFileName = false;
   self.hasTempFile = false;
   self.timeoutMs = config.requestTimeoutMs;
   self.deadline = time::now() + time::ms((long)self.timeoutMs);

   if (catch err = self.parseHeader(config, socket)) {
      self.free();
      return err~;
   }

   if (catch err = self.parseBody(config, socket)) {
      self.free();
      return err~;
   }
}

fn void? RequestData.parseHeader(&self, Config* config, TcpSocket* socket) {
   /*
    * Read the stream. Here is what we expect: 
    * <trace id>:<language list>:<extension>:<num bytes>\n
    * file bytes
    */

   /*
    * Read until we hit newline
    */
   String? headerLine = self.readToNewline(socket);

   if (catch err = headerLine) {
      log::error("error reading header line: %s", err);
      return err~;
   }
   defer alloc::free(self.allocator, headerLine);

   String[] parts = headerLine.tsplit(":");

   if (parts.len < 4) {
      log::error("invalid header. expected 4 parts, but got %d\n%s", parts.len, headerLine);
      return INVALID_HEADER~;
   }

   self.traceID = parts[0].copy(self.allocator);
   self.language = parts[1].copy(self.allocator);
   self.extension = parts[2].copy(self.allocator);
   self.hasHeader = true;

   int? numBytes = parts[3].to_int();

   if (catch err = numBytes) {
      log::error("[%s]: error converting numBytes from '%s' to integer: %s\n%s", parts[0], parts[3], err, headerLine);
      return UNEXPECTED_ERROR~;
   }

   if (numBytes < 0 || numBytes > config.maxRequestBytes) {
      return INVALID_MAX_BYTES~;
   }

   self.numBytes = (sz)numBytes;
}

fn void? RequestData.parseBody(&self, Config* config, TcpSocket* socket) {
   char[] buffer = alloc::new_array(self.allocator, char, self.numBytes);
   defer alloc::free(self.allocator, buffer);

   sz totalRead = 0;

   while (totalRead < self.numBytes) {
      sz? bytesRead = readWithTimeout(socket, buffer[totalRead:self.numBytes-totalRead], self.timeoutMs, self.deadline);

      if (catch err = bytesRead) {
         log::error("[%s]: error reading request body: %s", self.traceID, err);
         return UNEXPECTED_ERROR~;
      }

      if (bytesRead == 0) {
         return UNEXPECTED_EOF~;
      }

      totalRead += bytesRead;
   }

   /*
    * Write this to a temporary file. The file will use 
    * a UUID for the name, and be written to the temporary 
    * directory.
    */
   Path? tempPath = path::temp_directory(tmem)!;

   Uuid uuid = uuid::generate();
   String uuidString = uuid.to_string(self.allocator);
   defer alloc::free(self.allocator, uuidString);

   Path? fullPath = tempPath.append(tmem, uuidString, extension: self.extension);

   if (catch err = fullPath) {
      log::error("[%s]: error creating path for temp file: %s", self.traceID, err);
      return UNEXPECTED_ERROR~;
   }

   String fullPathString = (String)fullPath;

   if (catch err = file::save(fullPathString, buffer)) {
      log::error("[%s]: error saving temporary file '%s': %s", self.traceID, fullPathString, err);
      return UNEXPECTED_ERROR~;
   }

   self.fileName = fullPathString.copy(self.allocator);
   self.hasFileName = true;
   self.hasTempFile = true;
}

fn String? RequestData.readToNewline(&self, TcpSocket* socket) {
   DString content;
   char[1] buffer;
   sz bytesRead;
   sz totalBytesRead = 0;

   content = dstring::new(self.allocator);
   defer content.free();

   while (true) {
      bytesRead = readWithTimeout(socket, buffer[0:1], self.timeoutMs, self.deadline)!;

      if (bytesRead == 0) {
         return UNEXPECTED_EOF~;
      }

      if (buffer[0] == '\n') {
         break;
      }

      totalBytesRead += bytesRead;
      if (totalBytesRead > MAX_HEADER_BYTES) {
         log::error("header is larger than %d bytes. aborting.", MAX_HEADER_BYTES);
         return INVALID_HEADER~;
      }

      content.append_char(buffer[0]);
   }

   String result = content.copy_str(self.allocator);
   return result;
}

fn sz? readWithTimeout(TcpSocket* socket, char[] buffer, int timeoutMs, Time deadline) {
   Time now = time::now();

   if (now >= deadline) {
      return REQUEST_TIMEOUT~;
   }

   long remainingMs = (deadline - now).to_ms();
   long pollTimeoutMs = (long)timeoutMs;

   if (remainingMs <= 0) {
      return REQUEST_TIMEOUT~;
   }

   if (remainingMs < pollTimeoutMs) {
      pollTimeoutMs = remainingMs;
   }

   Poll[1] polls = {
      { .socket = socket.sock, .events = ANY_READ },
   };

   ulong? ready = net::poll_ms(polls[0:1], pollTimeoutMs);

   if (catch err = ready) {
      log::error("error polling socket: %s", err);
      return err~;
   }

   if (ready == 0) {
      return REQUEST_TIMEOUT~;
   }

   return socket.read(buffer);
}
