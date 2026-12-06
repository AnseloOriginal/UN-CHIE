-- Tiny synchronous event bus. This is how layers talk to each other
-- without reaching into each other's state.
-- Handlers receive (payload, event_name). Subscribe to "*" to see everything.

local Events = {}
Events.__index = Events

function Events.new()
	return setmetatable({ handlers = {} }, Events)
end

function Events:on(name, fn)
	assert(type(name) == "string", "event name must be a string")
	assert(type(fn) == "function", "event handler must be a function")
	local list = self.handlers[name]
	if not list then
		list = {}
		self.handlers[name] = list
	end
	list[#list + 1] = fn
end

function Events:emit(name, payload)
	payload = payload or {}
	local list = self.handlers[name]
	if list then
		for i = 1, #list do
			list[i](payload, name)
		end
	end
	local all = self.handlers["*"]
	if all then
		for i = 1, #all do
			all[i](payload, name)
		end
	end
end

return Events
