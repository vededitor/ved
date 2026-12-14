// SPDX-License-Identifier: GPL-3.0-or-later
module sqlsavepoint

// Typed boundary for the sibling Connection::exec prepared-statement service.
// The implementing connection executes the SQL synchronously and propagates errors.
pub interface Executor {
	exec(sql &string) !
}

// V represents Result<Option<R>> with a result containing an option field.
pub struct OptionalValue[R] {
pub:
	value ?R
}

// Run a set of commands within the context of a SAVEPOINT name. If the callback
// returns an error, the savepoint will be rolled back. Otherwise, the save
// point is released.
pub fn with_savepoint[R](connection &Executor, name &string, callback fn () !R) !R {
	begin := 'SAVEPOINT ${*name}'
	connection.exec(&begin)!
	result := callback() or {
		rollback := 'ROLLBACK TO ${*name};\nRELEASE ${*name}'
		connection.exec(&rollback)!
		return err
	}
	release := 'RELEASE ${*name}'
	connection.exec(&release)!
	return result
}

// Run a set of commands within the context of a SAVEPOINT name. If the callback
// returns Ok(None) or an error, the savepoint will be rolled back. Otherwise, the save
// point is released.
pub fn with_savepoint_rollback[R](connection &Executor, name &string, callback fn () !OptionalValue[R]) !OptionalValue[R] {
	begin := 'SAVEPOINT ${*name}'
	connection.exec(&begin)!
	result := callback() or {
		rollback := 'ROLLBACK TO ${*name};\nRELEASE ${*name}'
		connection.exec(&rollback)!
		return err
	}
	if result.value != none {
		release := 'RELEASE ${*name}'
		connection.exec(&release)!
	} else {
		rollback := 'ROLLBACK TO ${*name};\nRELEASE ${*name}'
		connection.exec(&rollback)!
	}
	return result
}
