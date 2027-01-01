// Google Search Console ownership check. Served here because Pages redirects *.html addresses. Do not remove.
export function onRequest() {
  return new Response('google-site-verification: google31859a09666d6cb5.html', {
    headers: { 'Content-Type': 'text/html; charset=utf-8' }
  });
}
