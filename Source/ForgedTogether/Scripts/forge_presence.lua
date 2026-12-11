-- Game camera access is supplied by the framework.
return function(options)
 local factory,why=options.framework.GetGameService('forge.presence')
 assert(factory,why)
 return factory(options)
end
