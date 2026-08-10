module ocrservice;

import libc;
import std::atomic::types;
import std::core::log;
import std::core::mem::alloc;
import std::io;
import std::net;
import std::net::tcp;
import std::thread;

Atomic{bool} stopping;

fn int main(String[] args)
{
   Config config;
   if (catch config.init(tmem)) {
      return 1;
   }

   String configString = config.to_string(tmem);
   log::info("config: %s", configString);
   alloc::free(tmem, configString);

   stopping.store(false);
   libc::signal(libc::SIGINT, &handleShutdownSignal);
   libc::signal(libc::SIGTERM, &handleShutdownSignal);

   /*
    * Start up the TCP server
    */
   ThreadSettings ts = { .priority = DEFAULT };
   ThreadPool pool;

   if (catch err = pool.init(tmem, config.maxThreads, thread_settings: ts)) {
      log::error("error initializing thread pool: %s", err);
      return 1;
   }

   defer pool.destroy();

   TcpServerSocket? server = tcp::listen(config.host, config.port, 16, REUSEADDR);

   if (catch err = server) {
      log::error("could not listen on '%s:%d'", config.host, config.port, category: log::CATEGORY_ERROR);
      return 1;
   }

   defer catch (void)server.close();
   log::info("server started on '%s:%d'", config.host, config.port, category: log::CATEGORY_NETWORK);

   /*
    * Loop until we have a sigint or sigterm
    */
   while (!stopping.load()) {
      /*
       * Pool for connections for 250ms. This allows time to receive
       * a stop request from the main program. 
       */
      Poll[1] polls = {
         { .socket = server.sock, .events = ANY_READ },
      };

      ulong? ready = net::poll_ms(polls[0:1], 250);
      
      if (catch err = ready) {
         log::error("unexpected error polling server socket: %s", err, category: log::CATEGORY_ERROR);
         continue;
      }

      if (ready == 0) {
         continue;
      }

      /*
       * We have a client. Create a client handler and assign it to a thread
       * in the pool for work.
       */
      TcpSocket? client = tcp::accept(&server);

      if (catch err = client) {
         log::error("unexpected error accepting client connection: %s", err, category: log::CATEGORY_ERROR);
         continue;
      }

      Handler* handler = alloc::new(mem, Handler);
      *handler = {
         .allocator = mem,
         .client = client,
         .config = &config,
      };

      if (catch err = pool.add_task(&handleClient, handler)) {
         log::error("error starting task handler: %s", err);

         if (catch closeErr = handler.client.close()) {
            log::error("error closing client socket after task handler failed to start: %s", closeErr);
         }

         alloc::free(mem, handler);
      }
   }

   log::info("shutting down server.", category: log::CATEGORY_APPLICATION);
	return 0;
}

fn void handleShutdownSignal(CInt signal) {
   stopping.store(true);
}
