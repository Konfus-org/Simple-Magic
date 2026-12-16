<*
 Work in progress, as in the C engine: the component registry's shape only.

 TODO: a The Machinery style approach. ECS, like other major systems, will be
 gems. Interfaces are defined in the core and components implement them: a
 component implementing 'Renderable' does not mean "call my render function
 now", it means "here is a unified callback so the render system can pull my
 vertices, materials and matrices into one linear buffer".
*>
module magic::ecs;
import std::collections::list;

alias Destructor = fn void(void* component);

struct Component
{
	String name;
	void* interface_table;
	void* implementation;
	Destructor destructor;
}

struct ComponentRegistry
{
	List{Component} registrations;
}
