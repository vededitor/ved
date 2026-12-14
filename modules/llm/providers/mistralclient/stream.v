// SPDX-License-Identifier: GPL-3.0-or-later
module mistralclient

pub struct Header implements IClone { pub: name string value string }
pub struct HttpRequest { pub: method string uri string headers []Header body string }
pub struct ReadLine { pub: line ?string }
pub interface ResponseBody {
mut:
	next_line() !ReadLine
	read_to_string() !string
	close()
}
pub struct BodyOwner implements Drop {
mut:
	body ResponseBody
	closed bool
}
pub fn new_body(body ResponseBody) BodyOwner { return BodyOwner{body: body} }
pub fn (mut owner BodyOwner) drop() {
	if owner.closed { return }
	owner.closed = true
	owner.body.close()
}
pub struct HttpResponse { pub: status int pub mut: body BodyOwner }
pub interface HttpClient { send(request HttpRequest) !HttpResponse }
pub struct UnavailableHttpClient {}
pub fn (client &UnavailableHttpClient) send(request HttpRequest) !HttpResponse { return error('HTTP transport adapter unavailable') }
pub struct NextResponse { pub: response ?StreamResponse }
pub struct CompletionStream implements Drop {
mut:
	body BodyOwner
	finished bool
}
pub fn (mut stream CompletionStream) drop() { stream.body.drop() }
pub fn (mut stream CompletionStream) next() !NextResponse {
	if stream.finished { return NextResponse{} }
	for {
		read := stream.body.body.next_line()!
		line := read.line or { stream.finished = true; return NextResponse{} }
		if !line.starts_with('data: ') { continue }
		payload := line[6..]
		if payload == '[DONE]' { continue }
		return NextResponse{response: decode_response(&payload)!}
	}
	return NextResponse{}
}
pub fn stream_completion(client &HttpClient, api_url &string, api_key &string, request Request, affinity ?string, extra_headers &[]Header) !CompletionStream {
	uri := '${*api_url}/chat/completions'
	trimmed_key := trim_api_key(api_key)
	mut headers := [Header{name: 'Content-Type', value: 'application/json'}, Header{name: 'Authorization', value: 'Bearer ${trimmed_key}'}]
	if value := affinity { headers << Header{name: 'x-affinity', value: value.clone()} }
	for header in extra_headers { headers << header.clone() }
	body := encode_request(&request)!
	mut response := client.send(HttpRequest{method: 'POST', uri: uri, headers: headers, body: body})!
	if response.status >= 200 && response.status < 300 { return CompletionStream{body: response.body} }
	defer { response.body.drop() }
	message := response.body.body.read_to_string()!
	return error('Failed to connect to Mistral API: ${response.status} ${message}')
}

fn is_unicode_whitespace(value rune) bool {
 return (value >= 0x09 && value <= 0x0d) || value == 0x20 || value == 0x85 || value == 0xa0 || value == 0x1680 || (value >= 0x2000 && value <= 0x200a) || value == 0x2028 || value == 0x2029 || value == 0x202f || value == 0x205f || value == 0x3000
}
fn trim_api_key(value &string) string {
 runes := value.runes()
 mut start := 0
 mut end := runes.len
 for start < end && is_unicode_whitespace(runes[start]) { start++ }
 for end > start && is_unicode_whitespace(runes[end - 1]) { end-- }
 return runes[start..end].string()
}
