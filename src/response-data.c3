module ocrservice;

import std::core::mem::alloc;
import std::io;

struct ResponseData {
   Allocator allocator;
   String traceID;
   String fileName;
   String language;
   int confidence;
   String extractedText;
}

fn void ResponseData.free(&self) {
   alloc::free(self.allocator, self.traceID);
   alloc::free(self.allocator, self.fileName);
   alloc::free(self.allocator, self.language);
   alloc::free(self.allocator, self.extractedText);
}

fn void ResponseData.init(&self, Allocator allocator, RequestData req, int confidence, String extractedText) {
   self.allocator = allocator;
   self.traceID = req.traceID.copy(allocator);
   self.fileName = req.fileName.copy(allocator);
   self.language = req.language.copy(allocator);
   self.confidence = confidence;
   self.extractedText = extractedText.copy(allocator);
}

fn void? ResponseData.send(&self, OutStream writer) {
   io::fprintf(writer, 
      "%s:%s:%s:%d:%s", 
      self.traceID,
      self.fileName,
      self.language,
      self.confidence,
      self.extractedText,
   )!;
}
