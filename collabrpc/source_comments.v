// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright Zed Industries, Inc. Original production comments retained verbatim.
module collabrpc

// rpc.rs:L79:C001
// // kubernetes gives terminated pods 10s to shutdown gracefully. After they're gone, we can clean up old resources.

// rpc.rs:L145:C002
// // Always mark `ended` even if sending `EndStream` on the wire fails, so that

// rpc.rs:L146:C003
// // `ended` reflects "the handler intended to end the stream". The caller still

// rpc.rs:L147:C004
// // gets the underlying error and routes through the Err arm of the handler,

// rpc.rs:L148:C005
// // which sends `respond_with_error` to terminate the client-side stream.

// rpc.rs:L247:C006
// /// The GeoIP country code for the user.

// rpc.rs:L955:C007
// // Handlers for foreground messages are pushed into the following `FuturesUnordered`.

// rpc.rs:L956:C008
// // This prevents deadlocks when e.g., client A performs a request to client B and

// rpc.rs:L957:C009
// // client B performs a request to client A. If both clients stop processing further

// rpc.rs:L958:C010
// // messages until their respective request completes, they won't have a chance to

// rpc.rs:L959:C011
// // respond to the other client's request and cause a deadlock.

// rpc.rs:L960:C012
// //

// rpc.rs:L961:C013
// // This arrangement ensures we will attempt to process earlier messages first, but fall

// rpc.rs:L962:C014
// // back to processing messages arrived later in the spirit of making progress.

// rpc.rs:L974:C015
// // Cache the concurrent_handlers here, so that we know what the

// rpc.rs:L975:C016
// // queue looks like as each handler starts

// rpc.rs:L993:C017
// // note: we copy all the fields from the parent span so we can query them in the logs.

// rpc.rs:L994:C018
// // (https://github.com/tokio-rs/tracing/issues/2670).

// rpc.rs:L1272:C019
// // Acquire connection guard before WebSocket upgrade

// rpc.rs:L1390:C020
// /// Acknowledges a ping from a client, used to keep the connection alive.

// rpc.rs:L1400:C021
// /// Creates a new room for calling (outside of channels)

// rpc.rs:L1438:C022
// /// Join a room from an invitation. Equivalent to joining a channel if there is one.

// rpc.rs:L1505:C023
// /// Rejoin room is used to reconnect to a room after connection errors.

// rpc.rs:L1619:C024
// // Stream this worktree's entries.

// rpc.rs:L1626:C025
// // todo(collab): Get this field from database

// rpc.rs:L1639:C026
// // Stream this worktree's diagnostics.

// rpc.rs:L1686:C027
// /// leave room disconnects from the room.

// rpc.rs:L1697:C028
// /// Updates the permissions of someone else in the room.

// rpc.rs:L1745:C029
// /// Call someone else into the current room

// rpc.rs:L1814:C030
// /// Cancel an outgoing call.

// rpc.rs:L1852:C031
// /// Decline an incoming call.

// rpc.rs:L1884:C032
// /// Updates other participants in the room with your current location.

// rpc.rs:L1903:C033
// /// Share a project into the room.

// rpc.rs:L1929:C034
// /// Unshare a project from the room.

// rpc.rs:L1973:C035
// /// Join someone elses shared project.

// rpc.rs:L2036:C036
// // todo(collab): Get this field from database

// rpc.rs:L2063:C037
// // First, we send the metadata associated with each worktree.

// rpc.rs:L2083:C038
// // Stream this worktree's entries.

// rpc.rs:L2090:C039
// // todo(collab): Get this field from database

// rpc.rs:L2103:C040
// // Stream this worktree's diagnostics.

// rpc.rs:L2155:C041
// /// Leave someone elses shared project.

// rpc.rs:L2175:C042
// /// Updates other participants with changes to the project

// rpc.rs:L2204:C043
// /// Updates other participants with changes to the worktree

// rpc.rs:L2277:C044
// /// Updates other participants with changes to the diagnostics

// rpc.rs:L2301:C045
// /// Updates other participants with changes to the worktree settings

// rpc.rs:L2325:C046
// /// Notify other participants that a language server has started.

// rpc.rs:L2348:C047
// /// Notify other participants that a language server has changed.

// rpc.rs:L2378:C048
// /// forward a project request to the host. These requests should be read only

// rpc.rs:L2379:C049
// /// as guests are allowed to send them.

// rpc.rs:L2399:C050
// /// forward a project stream request to the host. These requests should be read only

// rpc.rs:L2400:C051
// /// as guests are allowed to send them.

// rpc.rs:L2425:C052
// /// forward a project request to the host. These requests are disallowed

// rpc.rs:L2426:C053
// /// for guests.

// rpc.rs:L2516:C054
// /// Notify other participants that a new buffer has been created

// rpc.rs:L2536:C055
// /// Notify other participants that a new image has been created

// rpc.rs:L2556:C056
// /// Notify other participants that a buffer has been updated. This is

// rpc.rs:L2557:C057
// /// allowed for guests as long as the update is limited to selections.

// rpc.rs:L2617:C058
// /// Notify other participants that a project has been updated.

// rpc.rs:L2641:C059
// /// Start following another user in a call.

// rpc.rs:L2673:C060
// /// Stop following another user in a call.

// rpc.rs:L2702:C061
// /// Notify everyone following you of your current location.

// rpc.rs:L2718:C062
// // For now, don't send view update messages back to that view's current leader.

// rpc.rs:L2734:C063
// /// Get public data about users.

// rpc.rs:L2764:C064
// /// Search for users (to invite) buy Github login

// rpc.rs:L2803:C065
// /// Send a contact request to another user.

// rpc.rs:L2821:C066
// // Update outgoing contact requests of requester

// rpc.rs:L2832:C067
// // Update incoming contact requests of responder

// rpc.rs:L2850:C068
// /// Accept or decline a contact request

// rpc.rs:L2872:C069
// // Update responder with new contact

// rpc.rs:L2886:C070
// // Update requester with new contact

// rpc.rs:L2908:C071
// /// Remove a contact.

// rpc.rs:L2921:C072
// // Update outgoing contact requests of requester

// rpc.rs:L2934:C073
// // Update incoming contact requests of responder

// rpc.rs:L2984:C074
// /// Creates a new channel.

// rpc.rs:L3039:C075
// /// Delete a channel

// rpc.rs:L3053:C076
// // Notify members of removed channels

// rpc.rs:L3067:C077
// /// Invite someone to join a channel.

// rpc.rs:L3104:C078
// /// remove someone from a channel

// rpc.rs:L3146:C079
// /// Toggle the channel between public and private.

// rpc.rs:L3147:C080
// /// Care is taken to maintain the invariant that public channels only descend from public channels,

// rpc.rs:L3148:C081
// /// (though members-only channels can appear at any point in the hierarchy).

// rpc.rs:L3193:C082
// /// Alter the role for a user in the channel.

// rpc.rs:L3241:C083
// /// Change the name of a channel

// rpc.rs:L3273:C084
// /// Move a channel to a new parent.

// rpc.rs:L3361:C085
// /// Get the list of channel members

// rpc.rs:L3388:C086
// /// Accept or decline a channel invitation.

// rpc.rs:L3429:C087
// /// Join the channels' room

// rpc.rs:L3460:C088
// // If zed quits without leaving the room, and the user re-opens zed before the

// rpc.rs:L3461:C089
// // RECONNECT_TIMEOUT, we need to make sure that we kick the user out of the previous

// rpc.rs:L3462:C090
// // room they were in.

// rpc.rs:L3547:C091
// /// Start editing the channel notes

// rpc.rs:L3579:C092
// /// Edit the channel notes

// rpc.rs:L3630:C093
// /// Rejoin the channel notes after a connection blip

// rpc.rs:L3665:C094
// /// Stop editing the channel notes

// rpc.rs:L3727:C095
// /// Send a message to the channel

// rpc.rs:L3736:C096
// /// Delete a channel message

// rpc.rs:L3753:C097
// /// Mark a channel message as read

// rpc.rs:L3761:C098
// /// Mark a buffer version as synced

// rpc.rs:L3780:C099
// /// Start receiving chat updates for a channel

// rpc.rs:L3789:C100
// /// Stop receiving chat updates for a channel

// rpc.rs:L3797:C101
// /// Retrieve the chat history for a channel

// rpc.rs:L3806:C102
// /// Retrieve specific chat messages

// rpc.rs:L3815:C103
// /// Retrieve the current users notifications

// rpc.rs:L3837:C104
// /// Mark notifications as read

// rpc.rs:L3869:C105
// // We should never receive a frame while reading the message, according

// rpc.rs:L3870:C106
// // to the `tungstenite` maintainers:

// rpc.rs:L3871:C107
// //

// rpc.rs:L3872:C108
// // > It cannot occur when you read messages from the WebSocket, but it

// rpc.rs:L3873:C109
// // > can be used when you want to send the raw frames (e.g. you want to

// rpc.rs:L3874:C110
// // > send the frames to the WebSocket without composing the full message first).

// rpc.rs:L3875:C111
// // >

// rpc.rs:L3876:C112
// // > — https://github.com/snapview/tungstenite-rs/issues/268
