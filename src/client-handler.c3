module ocrservice;

import std::core::string;
import std::core::log;
import std::core::mem::alloc;
import std::io;
import std::net::tcp;

faultdef UNEXPECTED_ERROR;
faultdef ERR_READING_IMAGE_FILE;
faultdef ERR_INIT_TESSERACT;
faultdef ERR_TESSERACT_RECOGNITION;
faultdef ERR_TESSERACT_OCR;

struct Handler {
   Allocator allocator;
   TcpSocket client;
   Config* config;
}

fn void handleClient(void* arg) {
   log::info("starting handler for client...", category: log::CATEGORY_NETWORK);

   Handler* handler = arg;
   defer alloc::free(handler.allocator, handler);

   @pool_init(mem, 1024 * 64) {
      defer catch (void)handler.client.close();

      if (catch err = handler.run(handler.config)) {
         log::error("error in client handler: %s", err, category: log::CATEGORY_ERROR);
      }

      if (catch err = handler.client.shutdown(SocketShutdownHow.SEND)) {
         log::error("error sending client shutdown: %s", err, category: log::CATEGORY_ERROR);
      }
   };
}

fn void? Handler.run(&self, Config* config) {
   return self.handleStreams(config, &self.client);
}

fn void? Handler.handleStreams(&self, Config* config, TcpSocket* socket) {
   RequestData request; 

   if (catch err = request.init(tmem, config, socket)) {
      log::error("an error occurred parsing the request. aborting client handler: %s", err);
      return UNEXPECTED_ERROR~;
   }

   defer request.free();

   log::info("[%s]: preparing ocr extract...", request.traceID);

   TessBaseApi* handle;
   Pix* img;

   /*
    * Get an image handle 
    */
   ZString fileName = request.fileName.zstr_tcopy();
   img = pixRead(fileName);

   if (img == null) {
      log::error("[%s]: error reading '%s' from pix library", request.traceID, request.fileName, category: log::CATEGORY_ERROR);
      return ERR_READING_IMAGE_FILE~;
   }

   defer pixDestroy(&img);

   log::info("[%s]: image handle acquired...", request.traceID);

   /*
    * Get a Tesseract API handle
    */
   handle = tess_baseApiCreate();

   if (handle == null) {
      log::error("[%s]: tesseract baseApiCreate failed", request.traceID, category: log::CATEGORY_ERROR);
      return ERR_INIT_TESSERACT~;
   }

   defer tess_baseApiDelete(handle);
   ZString language = request.language.zstr_tcopy();

   if (tess_baseApiInit3(handle, null, language) != 0) {
      log::error("[%s]: error initializing tesseract", request.traceID, category: log::CATEGORY_ERROR);
      return ERR_INIT_TESSERACT~;
   }

   defer tess_baseApiEnd(handle);

   log::info("[%s]: tesseract engine initialized...", request.traceID);

   /*
    * Attempt to get the text from the image
    */ 
   tess_baseApiSetImage2(handle, img);

   if (tess_baseApiRecognize(handle, null) != 0) {
      log::error("[%s]: error in tesseract recognition", request.traceID, category: log::CATEGORY_ERROR);
      return ERR_TESSERACT_RECOGNITION~;
   }

   ZString text = tess_baseApiGetUtf8Text(handle);

   if (text == null) {
      log::error("[%s]: error reading text from image (OCR)", request.traceID, category: log::CATEGORY_ERROR);
      return ERR_TESSERACT_OCR~;
   }

   CInt confidence = tess_baseApiMeanTextConf(handle);
   defer tess_deleteText(text);
   String extractedText = text.tcopy();

   /*
    * Respond to the client 
    */
   ResponseData resp;
   resp.init(self.allocator, request, (int)confidence, extractedText);
   defer resp.free();

   if (catch err = resp.send(socket)) {
      log::error("[%s]: error sending OCR response: %s", request.traceID, err, category: log::CATEGORY_ERROR);
      return UNEXPECTED_ERROR~;
   }

   log::info("[%s]: ocr process complete", request.traceID);
}
