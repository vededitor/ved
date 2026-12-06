// SPDX-License-Identifier: GPL-3.0-or-later
module sqlezconnection

// Original production commentary, retained verbatim.
// Turn on extended error codes
// Wait for the database lock to be released instead of failing
// immediately with SQLITE_BUSY. Some databases (e.g. the agent
// threads database) are shared between Zed instances, so transient
// lock contention is expected; failing fast turns it into a
// storm of dropped saves and retry churn.
/// Attempts to open the database at uri. If it fails, a shared memory db will be opened
/// instead.
// ALTER TABLE is a weird statement. When preparing the statement the table's
// existence is checked *before* syntax checking any other part of the statement.
// Therefore, we need to make sure that the table has been created before calling
// prepare. As we don't want to trash whatever database this is connected to, we
// create a new in-memory DB to test.
// Original spelling: //This should always succeed, if it doesn't then you really should know about it
