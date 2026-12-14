// SPDX-License-Identifier: GPL-3.0-or-later
module predictionopenaiclient

import os
import time
import modules.llm.providers.openaiclient as wire
import sync.arc

pub struct MissingHost {}
fn missing() IError { return error('OpenAI HTTP/batches/sqlez adapter is not connected') }
pub fn (_ &MissingHost) new_http_client() !arc.Arc[Resource] { return missing() }
pub fn (_ &MissingHost) environment(name &string) ?string { return os.getenv_opt(*name) }
pub fn (_ &MissingHost) open_database(_ &string) !arc.Arc[Resource] { return missing() }
pub fn (_ &MissingHost) execute(_ &Resource,_ &string,_ &[]?string) ! { return missing() }
pub fn (_ &MissingHost) select(_ &Resource,_ &string,_ &[]?string) ![]Row { return missing() }
pub fn (_ &MissingHost) begin_savepoint(_ &Resource,_ &string) ! { return missing() }
pub fn (_ &MissingHost) release_savepoint(_ &Resource,_ &string) ! { return missing() }
pub fn (_ &MissingHost) rollback_savepoint(_ &Resource,_ &string) ! { return missing() }
pub fn (_ &MissingHost) bind_text(_ &Resource,_ int,_ ?string) !int { return missing() }
pub fn (_ &MissingHost) non_streaming(_ &Resource,_ &string,_ &string,_ wire.Request) !wire.Response { return missing() }
pub fn (_ &MissingHost) retrieve_batch(_ &Resource,_ &string,_ &string,_ &string) !BatchStatus { return missing() }
pub fn (_ &MissingHost) download_file(_ &Resource,_ &string,_ &string,_ &string) !string { return missing() }
pub fn (_ &MissingHost) parse_output(_ &string) ![]BatchResult { return missing() }
pub fn (_ &MissingHost) batch_item_line(_ string,_ wire.Request) !string { return missing() }
pub fn (_ &MissingHost) upload_file(_ &Resource,_ &string,_ &string,_ &string,_ []u8) !string { return missing() }
pub fn (_ &MissingHost) create_batch(_ &Resource,_ &string,_ &string,_ string) !BatchStatus { return missing() }
pub fn (_ &MissingHost) now_timestamp() i64 { return time.now().unix() }
pub fn (_ &MissingHost) log(_ &string,_ &string) {}
