// vtest vflags: -ownership
module ximhandler

fn test_owned_preedit_and_commit() {
	mut handler := new()
	handler.window = 9
	preedit := '日本語'.to_owned()
	handler.handle_preedit_draw(&preedit)
	if event := handler.last_callback_event {
		assert event is XimPreeditEvent
		if event is XimPreeditEvent {
			assert event.window == 9
			assert event.text == preedit
		}
	} else { panic('missing preedit') }
	handler.handle_commit(&preedit)
	if event := handler.last_callback_event {
		assert event is XimCommitEvent
		if event is XimCommitEvent { assert event.text == preedit }
	} else { panic('missing commit') }
}
