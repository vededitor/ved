// SPDX-License-Identifier: GPL-3.0-or-later
// Original production comments retained from crates/collab/src/services/user_service.rs.
module collabuserservice

// NOTE: This method is only tangentially related to users, but we're putting it on the `UserService` to avoid

// introducing a separate service.

//

// We're also using the `proto::ChannelMember` representation in the return type, as we don't yet have a domain

// representation of a channel member (and doesn't seem necessary to introduce one, at this point).

/// A [`UserService`] implementation backed by Cloud.
