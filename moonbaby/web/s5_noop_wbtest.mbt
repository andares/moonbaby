// White-box test for the internal no-op HTTP status callback seam.

///|
test "noop_loader_http_cb is a pure no-op" {
  noop_loader_http_cb(404, "text/plain")
  noop_loader_http_cb(200, "")
}
