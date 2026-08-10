module ocrservice;

import std::core::string;

/*
 * Pix external definitions
 */
alias Pix = void;

extern fn Pix* pixRead(ZString filename);
extern fn void pixDestroy(Pix** ppix);

/*
 * Tesseract external definitions
 */
alias TessBaseApi = void;
alias Etext_Desc = void;

extern fn ZString tess_version() @cname("TessVersion");
extern fn TessBaseApi* tess_baseApiCreate() @cname("TessBaseAPICreate");
extern fn CInt tess_baseApiInit3(TessBaseApi* handle, ZString datapath, ZString language) @cname("TessBaseAPIInit3");
extern fn void tess_baseApiSetImage2(TessBaseApi* handle, Pix* pix) @cname("TessBaseAPISetImage2");
extern fn CInt tess_baseApiRecognize(TessBaseApi* handle, Etext_Desc* monitor) @cname("TessBaseAPIRecognize");
extern fn ZString tess_baseApiGetUtf8Text(TessBaseApi* handle) @cname("TessBaseAPIGetUTF8Text");
extern fn CInt tess_baseApiMeanTextConf(TessBaseApi* handle) @cname("TessBaseAPIMeanTextConf");
extern fn void tess_deleteText(ZString text) @cname("TessDeleteText");
extern fn void tess_baseApiEnd(TessBaseApi* handle) @cname("TessBaseAPIEnd");
extern fn void tess_baseApiDelete(TessBaseApi* handle) @cname("TessBaseAPIDelete");
