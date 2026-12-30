local main, finish = ...
return function(...)
	finish(xpcall(main, function(problem)
		return debug.traceback(tostring(problem), 2)
	end, ...))
end
