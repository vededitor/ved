module sqlezthreadsafe

pub fn background_thread_queue() QueueConstructor { return QueueConstructor{kind:.background} }
pub fn locking_queue() QueueConstructor { return QueueConstructor{kind:.locking} }

pub fn construct_queue(constructor QueueConstructor,mut runtime Runtime) WriteQueue {
	mut owned:=constructor
	match owned.kind {
		.background {
			channel:=runtime.new_channel()
			name:='sqlezWorker'
			runtime.spawn_worker(&name,Worker{receiver:channel.receiver.clone()}) or { panic(err) }
			queue:=WriteQueue{kind:.background,native:channel.sender.clone()}
			drop_owned(channel)
			return queue
		}
		.locking { return WriteQueue{kind:.locking,native:runtime.new_mutex()} }
		.custom {
			if owned.capture.len!=1 { panic('missing custom write queue constructor') }
			return runtime.custom_queue(take_resource(mut owned.capture)) or { panic(err) }
		}
	}
}

pub fn dispatch(queue &WriteQueue,job QueuedWrite,mut runtime Runtime) {
	match queue.kind {
		.background { runtime.send_write(&queue.native,job) or { panic('Could not send write action to background thread') } }
		.locking {
			guard:=runtime.lock_mutex(&queue.native)
			execute_write(job,mut runtime)
			drop_owned(guard)
		}
		.custom { runtime.custom_dispatch(&queue.native,job) }
	}
}

pub fn background_worker(worker Worker,mut runtime Runtime) {
	for {
		mut received:=runtime.receive_write(&worker.receiver) or { return }
		if received.jobs.len==0 { return }
		execute_write(take_job(mut received.jobs),mut runtime)
		drop_owned(received)
	}
}

fn take_resource(mut values []Resource) Resource { return values.pop() }
fn take_job(mut values []QueuedWrite) QueuedWrite { return values.pop() }
