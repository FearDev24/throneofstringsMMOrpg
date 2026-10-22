class_name HashJobs
extends RefCounted
## Password hashing off the game loop (launch review 2026-10-22, quick win 7). PBKDF2 at the
## recommended 200 000 rounds takes about 0.6 s in GDScript: on the main thread every login or
## sign-up froze the world for everyone. Here the work runs on the WorkerThreadPool and the
## caller's `done` runs on the main thread once it is finished (poll(), called every tick).
##
## Below ASYNC_MIN rounds (tests, local servers) the work runs at once, in the caller: the same
## code path, no threads, results right away.
##
## `work` must only touch its own values (PasswordHasher is pure): never the game state.

const ASYNC_MIN := 50000
var _jobs: Array = []           # [task id, [result], done]

## Runs `work` (-> result) and then `done(result)` on the main thread.
func run(iterations: int, work: Callable, done: Callable) -> void:
	if iterations < ASYNC_MIN:
		done.call(work.call())
		return
	var box := [null]
	var id := WorkerThreadPool.add_task(func(): box[0] = work.call(), false, "password hash")
	_jobs.append([id, box, done])

## Hands finished results to their callers. Called every tick on the main thread.
func poll() -> void:
	if _jobs.is_empty():
		return
	for j in _jobs.duplicate():
		if WorkerThreadPool.is_task_completed(int(j[0])):
			WorkerThreadPool.wait_for_task_completion(int(j[0]))
			_jobs.erase(j)
			(j[2] as Callable).call(j[1][0])

func pending() -> int:
	return _jobs.size()

## Waits for every job (server shutdown, tests).
func finish_all() -> void:
	while not _jobs.is_empty():
		OS.delay_msec(5)
		poll()
