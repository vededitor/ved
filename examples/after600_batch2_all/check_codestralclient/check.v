// Public ownership integration control from modules/llm/providers/codestralclient/ownership_fixtures/positive.v.txt.
module check_codestralclient
import modules.llm.providers.codestralclient
import sync.arc
pub fn run() {
 client := arc.new(codestralclient.HttpClient{})
 delegate := codestralclient.new(client.clone())
 assert !delegate.is_refreshing()
 assert !delegate.is_refreshing()
 assert client.strong_count() == 2
}
