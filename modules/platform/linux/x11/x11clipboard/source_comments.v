// SPDX-License-Identifier: Apache-2.0 OR MIT
module x11clipboard

// Source comments preserved in source order; adapter decisions are documented separately.

/*
 * Copyright 2022 - 2025 Zed Industries, Inc.
 * License: Apache-2.0
 * See LICENSE-APACHE for complete license terms
 *
 * Adapted from the x11 submodule of the arboard project https://github.com/1Password/arboard
 *
 * SPDX-License-Identifier: Apache-2.0 OR MIT
 *
 * Copyright 2022 The Arboard contributors
 *
 * The project to which this file belongs is licensed under either of
 * the Apache 2.0 or the MIT license at the licensee's choice. The terms
 * and conditions of the chosen license apply to this file.
 */

// More info about using the clipboard on X11:

// https://tronche.com/gui/x/icccm/sec-2.html#s-2.6

// https://freedesktop.org/wiki/ClipboardManager/

// Text in ISO Latin-1 encoding

// See: https://tronche.com/gui/x/icccm/sec-2.html#s-2.6.2

// Text in unknown encoding

// See: https://tronche.com/gui/x/icccm/sec-2.html#s-2.6.2

// HTML: b"text/html",

// URI_LIST: b"text/uri-list",

// This is just some random name for the property on our window, into which

// the clipboard owner writes the data we requested.

// Some clipboard items, like images, may take a very long time to produce a

// `SelectionNotify`. Multiple seconds long.

/// Join handle to the thread which serves selection requests.

/// The X display every clipboard connection uses.

/// The context for the thread which serves clipboard read

/// requests coming to us.

// create a new connection to an X11 server

// Just in case that some program reports SelectionNotify events

// with XCB_EVENT_MASK_PROPERTY_CHANGE mask.

// To receive DestroyNotify event and stop the message loop.

// create the window

// copy as much as possible from the parent, because no other specific input is needed

// don't subscribe to any special events because we are requesting everything we need ourselves

/// Mutex around nothing to use with the below condvar.

/// A condvar that is notified when the contents of this clipboard are changed.

///

/// This is associated with `Self::mutex`.

/// The atom representing the format in which the data is encoded.

// ICCCM version 2, section 2.6.1.3 states that we should re-assert ownership whenever data

// changes.

// Just setting the data, and the `serve_requests` will take care of the rest.

// Lock the mutex to both ensure that no wakers of `data_changed` can wake us between

// dropping the `data_guard` and calling `wait[_for]` and that we don't we wake other

// threads in that position.

// Notify any existing waiting threads that we have changed the data in the selection.

// It is important that the mutex is locked to prevent this notification getting lost.

/// `formats` must be a slice of atoms, where each atom represents a target format.

/// The first format from `formats`, which the clipboard owner supports will be the

/// format of the return value.

// if we are the current owner, we can get the current clipboard ourselves

// This shouldn't happen since the format is from the TARGETS list.

// Delete the property so that we can detect (using property notify)

// when the selection owner receives our request.

// request to convert the clipboard selection to our data type(s)

// The first response after requesting a selection.

// This means we received an indication that an the

// data is going to be sent INCRementally. Let's

// reset our timeout.

// If the previous SelectionNotify event specified that the data

// will be sent in INCR segments, each segment is transferred in

// a PropertyNotify event.

// The property being set to NONE means that the `convert_selection`

// failed.

// According to: https://tronche.com/gui/x/icccm/sec-2.html#s-2.4

// the target must be set to the same as what we requested.

// Accept any property type. The property type will typically match the format type except

// when it is `TARGETS` in which case it is `ATOM`. `ANY` is provided to handle the case

// where the clipboard is not convertible to the requested format. In this case

// `reply.type_` will have format information, but `bytes` will only be non-empty if `ANY`

// is provided.

// request the selection

// we found something

// Note that we call the get_property again because we are

// indicating that we are ready to receive the data by deleting the

// property, however deleting only works if the type matches the

// property type. But the type didn't match in the previous call.

/// Returns Ok(true) when the incr_data is ready

// This must mean the selection owner received our request, and is

// now preparing the data

// log::trace!("Received segment. value_len {}", reply.value_len,);

// This indicates that all the data has been sent.

// Let's reset our timeout, since we received a valid chunk.

// Not yet complete

// we are asked for a list of supported conversion targets

// When we are storing a UTF8 string,

// add all equivalent formats to the supported targets

// TODO: change to `AtomEnum::ATOM`

// This must mean that we lost ownership of the data

// since the other side requested the selection.

// Let's respond with the property set to none.

// on failure we notify the requester of it

// tell the requestor that we finished sending data

// This shouldn't really ever happen but let's just check.

// We are not owning the clipboard, nothing to do.

// If we don't have any data, there's nothing to do.

// It's important that we lock the state before sending the request

// because we don't want the request server thread to lock the state

// after the request but before we can lock it here.

// Note that we are using a parking_lot condvar here, which doesn't wake up

// spuriously

// Not sure if unlocking the mutex is necessary here but better safe than sorry.

// This window is being destroyed.

// TODO: check if this works

// Someone else has new content in the clipboard, so it is

// notifying us that we should delete our data now.

// It is important that this mutex is locked at the time of calling

// `notify_all` to prevent notifications getting lost in case the sleeping

// thread has unlocked its `data_guard` and is just about to sleep.

// It is also important that the RwLock is kept write-locked for the same

// reason.

// Someone is requesting the clipboard content from us.

// if we are in the progress of saving to the clipboard manager

// make sure we save that we have finished writing

// Only set written, when the actual contents were written,

// not just a response to what TARGETS we have.

// if we have written and notified, make sure to notify that we are done

// We've requested the clipboard content and this is the answer.

// Considering that this thread is not responsible for reading

// clipboard contents, this must come from the clipboard manager

// signaling that the data was handed over successfully.

// Note that some clipboard managers send a selection notify

// before even sending a request for the actual contents.

// (That's why we use the "notified" & "written" flags)

// One would think that we could also finish if the property

// here is set 0, because that indicates failure. However

// this is not the case; for example on KDE plasma 5.18, we

// immediately get a SelectionNotify with property set to 0,

// but following that, we also get a valid SelectionRequest

// from the clipboard manager.

// May be useful for debugging but nothing else really.

// log::trace!("Received unwanted event: {:?}", event);

/// Returns the process's clipboard, connecting it to `display` if it doesn't exist yet.

// At this point we know that the clipboard does not exist.

// image formats first, as they are more specific, and read will return the first

// format that the contents can be converted to

// ISO Latin-1

// See: https://stackoverflow.com/questions/28169745/what-are-the-options-to-convert-iso-8859-1-latin-1-to-a-string-utf-8

// There are always at least 3 owners:

// the global, the server thread, and one `Clipboard::inner`

// We start with locking the global guard to prevent race

// conditions below.

// If the are the only owners of the clipboard are ourselves and

// the global object, then we should destroy the global object,

// and send the data to the clipboard manager.

//

// The handover waits for the clipboard manager, so it runs on its own thread rather

// than blocking this one, which can be the UI thread switching display modes. A

// clipboard created meanwhile is independent of this one.

/// Threads handing a dropped clipboard's data to the clipboard manager.

/// Waits for dropped clipboards to finish handing their data to the clipboard manager.

///

/// Called before the process exits, which would otherwise lose data still being handed over.

/// Hands the clipboard's data to the clipboard manager, then stops serving it.

// Let's try extracting the error message

/// Clipboard selection

///

/// Linux has a concept of clipboard "selections" which tend to be used in different contexts. This

/// enum provides a way to get/set to a specific clipboard

///

/// See <https://specifications.freedesktop.org/clipboards-spec/clipboards-0.1.txt> for a better

/// description of the different clipboards.

/// Typically used selection for explicit cut/copy/paste actions (ie. windows/macos like

/// clipboard behavior)

/// Typically used for mouse selections and/or currently selected text. Accessible via middle

/// mouse click.

/// The secondary clipboard is rarely used but theoretically available on X11.

/// Configuration on how long to wait for a new X11 copy event is emitted.

/// Waits until the given [`Instant`] has reached.

/// Waits forever until a new event is reached.

/// It shouldn't wait.

/// The clipboard contents were not available in the requested format.

/// This could either be due to the clipboard being empty or the clipboard contents having

/// an incompatible format to the requested one (eg when calling `get_image` on text)

/// The native clipboard is not accessible due to being held by an other party.

///

/// This "other party" could be a different process or it could be within

/// the same program. So for example you may get this error when trying

/// to interact with the clipboard from multiple threads at once.

///

/// Note that it's OK to have multiple `Clipboard` instances. The underlying

/// implementation will make sure that the native clipboard is only

/// opened for transferring data and then closed as soon as possible.

/// The image or the text that was about the be transferred to/from the clipboard could not be

/// converted to the appropriate format.

/// Any error that doesn't fit the other error types.

///

/// The `description` field is only meant to help the developer and should not be relied on as a

/// means to identify an error case during runtime.

// Original disabled logging spelling: //log::trace!("Received unwanted event: {:?}", event);
