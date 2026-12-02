// React routes like /dashboard have no file in S3: serve index.html instead.
// Paths with a dot (/assets/app.js, /favicon.svg) pass through unchanged.
function handler(event) {
    var request = event.request;
    var lastSegment = request.uri.split('/').pop();
    if (lastSegment.indexOf('.') === -1) {
        request.uri = '/index.html';
    }
    return request;
}
