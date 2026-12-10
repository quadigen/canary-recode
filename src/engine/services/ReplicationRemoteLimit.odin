package services

import classes "../classes"
import signals "../signals"
import vm "../vm"

Replication_Remote_Rate :: struct {
	tokens:      f64,
	updated_ms:  u32,
	reported_ms: u32,
	started:     bool,
}

REMOTE_RATE_REPORT_INTERVAL_MS :: 1000

replication_remote_rate_allow :: proc(
	service: ^ReplicatorService,
	L: ^vm.State,
	connection: ^Replication_Peer,
	entity_id: u32,
	remote: ^classes.Object,
) -> bool {
	if service.mode != .Server || connection == nil || remote == nil {return true}
	limit := classes.Remote_Rate_Limit(remote)
	if limit <= 0 {return true}
	if connection.remote_rates == nil {connection.remote_rates = make(map[u32]Replication_Remote_Rate)}
	now := transport_time_get()
	state := connection.remote_rates[entity_id]
	capacity := max(limit, 1)
	if !state.started {
		state = {tokens = capacity, updated_ms = now, started = true}
	} else {
		elapsed := f64(transmute(i32)(now - state.updated_ms))
		if elapsed > 0 {
			state.tokens = min(capacity, state.tokens + elapsed * limit / 1000)
			state.updated_ms = now
		}
	}
	allowed := state.tokens >= 1
	if allowed {
		state.tokens -= 1
	} else {
		service.remote_calls_limited += 1
		if state.reported_ms == 0 ||
		   transmute(i32)(now - state.reported_ms) >= REMOTE_RATE_REPORT_INTERVAL_MS {
			state.reported_ms = now
			connection.remote_rates[entity_id] = state
			replication_fire_remote_rate_limited(service, L, connection, remote)
			return false
		}
	}
	connection.remote_rates[entity_id] = state
	return allowed
}

replication_fire_remote_rate_limited :: proc(
	service: ^ReplicatorService,
	L: ^vm.State,
	connection: ^Replication_Peer,
	remote: ^classes.Object,
) {
	if L == nil ||
	   service.remote_rate_limited_signal == nil ||
	   connection.player == nil ||
	   connection.player.destroyed ||
	   remote.destroyed {return}
	top := vm.StackTop(L)
	defer vm.SetStackTop(L, top)
	classes.Push_Object(L, &connection.player.object)
	classes.Push_Object(L, remote)
	signals.Fire(L, service.remote_rate_limited_signal, 2)
}
