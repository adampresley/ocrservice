module ocrservice;

import std::core::mem::alloc;
import std::core::string;
import std::os::env;

struct Config {
   Allocator allocator;
   String host;
   int port;
   int maxThreads;
   int maxRequestBytes;
   int requestTimeoutMs;
}

fn void Config.free(&self) {
   alloc::free(self.allocator, self.host);
}

fn void? Config.init(&self, Allocator allocator) {
   self.allocator = allocator;

   /*
    * Get host 
    */
   String? host = env::get_var(tmem, "HOST");

   if (catch err = host) {
      log::error("error reading HOST env var: %s", err, category: log::CATEGORY_ERROR);
      return err~;
   }

   self.host = host.copy(allocator);

   /*
    * Get port 
    */
   String? portString = env::get_var(tmem, "PORT");

   if (catch err = portString) {
      log::error("error reading PORT env var: %s", err, category: log::CATEGORY_ERROR);
      return err~;
   }

   int? port = portString.to_int();

   if (catch err = port) {
      log::error("invalid PORT value '%s': %s", portString, err, category: log::CATEGORY_ERROR);
      return err~; 
   }

   self.port = port;

   /*
    * Get max threads. This is optional. Default is 10 
    */
   if (try maxThreadsString = env::get_var(tmem, "MAX_THREADS")) {
      int? maxThreads = maxThreadsString.to_int();

      if (catch err = maxThreads) {
         log::error("invalid MAX_THREADS value '%s': %s", maxThreadsString, err);
         return err~;
      }

      if (maxThreads <= 0 || maxThreads > 64) {
         log::error("invalid MAX_THREADS setting. must be between 1 and 64");
         return UNEXPECTED_ERROR~;
      }

      self.maxThreads = maxThreads;

   } else {
      self.maxThreads = 10;
   }

   /*
    * Get max request bytes. This is optional. Default is 50 MiB
    */
   if (try maxRequestBytesString = env::get_var(tmem, "MAX_REQUEST_BYTES")) {
      int? maxRequestBytes = maxRequestBytesString.to_int();

      if (catch err = maxRequestBytes) {
         log::error("invalid MAX_REQUEST_BYTES value '%s': %s", maxRequestBytesString, err);
         return err~;
      }

      self.maxRequestBytes = maxRequestBytes;

   } else {
      self.maxRequestBytes = 52428800;
   }

   /*
    * Request timeout in milliseconds. This is optional. Default is 60000 milliseconds (60s)
    */
   if (try requestTimeoutMsString = env::get_var(tmem, "REQUEST_TIMEOUT_MS")) {
      int? requestTimeoutMs = requestTimeoutMsString.to_int();

      if (catch err = requestTimeoutMs) {
         log::error("invalid REQUEST_TIMEOUT_MS value '%s': %s", requestTimeoutMsString, err);
         return err~;
      }

      if (requestTimeoutMs <= 0) {
         log::error("invalid REQUEST_TIMEOUT_MS value '%s': must be greater than zero", requestTimeoutMsString);
         return UNEXPECTED_ERROR~;
      }

      self.requestTimeoutMs = requestTimeoutMs;

   } else {
      self.requestTimeoutMs = 60000;
   }
}

fn String Config.to_string(&self, Allocator allocator) {
   return string::format(allocator, "HOST='%s' PORT='%d' MAX_THREADS='%d' MAX_REQUEST_BYTES='%d' REQUEST_TIMEOUT_MS='%d'", self.host, self.port, self.maxThreads, self.maxRequestBytes, self.requestTimeoutMs);
}
