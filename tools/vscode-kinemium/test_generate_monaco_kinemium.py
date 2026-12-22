import unittest

from generate_monaco_kinemium import (
    add_declared_table_members,
    collect_global_functions,
    collect_global_names,
    collect_global_types,
    collect_value_types,
    parse_function_field,
)


class DeclaredTableMemberTests(unittest.TestCase):
    def test_static_datatype_constructors_are_indexed(self):
        members = {
            "CFrame": {
                "parent": None,
                "properties": [],
                "methods": [
                    {
                        "name": "Lerp",
                        "parameters": ["goal: CFrame", "alpha: number"],
                        "returns": "CFrame",
                        "documentation": "",
                    }
                ],
            }
        }
        source = '''declare CFrame: {
    new: (...number) -> CFrame,
    identity: CFrame,
    Lerp: (goal: CFrame, alpha: number) -> CFrame,
}
'''

        add_declared_table_members(source, members)

        methods = {entry["name"]: entry for entry in members["CFrame"]["methods"]}
        properties = {entry["name"]: entry for entry in members["CFrame"]["properties"]}
        self.assertIn("new", methods)
        self.assertEqual(methods["new"]["parameters"], ["...number"])
        self.assertEqual(methods["new"]["returns"], "CFrame")
        self.assertIn("identity", properties)
        self.assertEqual(len([entry for entry in members["CFrame"]["methods"] if entry["name"] == "Lerp"]), 1)

    def test_global_library_functions_and_constants_are_indexed(self):
        members = {}
        source = '''declare math: {
    clamp: (n: number, min: number, max: number) -> number,
    pi: number,
}
'''

        add_declared_table_members(source, members)

        methods = {entry["name"]: entry for entry in members["math"]["methods"]}
        properties = {entry["name"]: entry for entry in members["math"]["properties"]}
        self.assertEqual(methods["clamp"]["parameters"], ["n: number", "min: number", "max: number"])
        self.assertEqual(methods["clamp"]["returns"], "number")
        self.assertIn("pi", properties)


    def test_inline_nested_global_tables_are_indexed(self):
        members = {}
        source = """declare _RUNTIME: {name: string, version: {display: string}, url: string?}
"""

        add_declared_table_members(source, members)

        properties = {entry["name"]: entry for entry in members["_RUNTIME"]["properties"]}
        self.assertEqual(set(properties), {"name", "version", "url"})
        self.assertEqual(properties["version"]["type"], "{display: string}")

    def test_global_declarations_add_names_without_mistaking_types_for_globals(self):
        sources = [
            """declare extern type CFrame with end
declare CFrame: {new: () -> CFrame}
declare Classes: {define: (name: string) -> ()}
declare function gcinfo(): number
""",
            """@checked declare function getfenv(target: any): {[string]: any}
""",
        ]

        names = set(collect_global_names(sources))

        self.assertIn("Classes", names)
        self.assertIn("gcinfo", names)
        self.assertIn("getfenv", names)
        self.assertNotIn("CFrame", names)

    def test_intersection_signatures_become_overloads(self):
        entry = parse_function_field(
            "new",
            "((position: Vector3?) -> CFrame) & ((x: number, y: number, z: number) -> CFrame)",
        )

        self.assertEqual(entry["parameters"], ["position: Vector3?"])
        self.assertEqual(
            [overload["parameters"] for overload in entry["overloads"]],
            [["position: Vector3?"], ["x: number", "y: number", "z: number"]],
        )
        self.assertEqual({overload["returns"] for overload in entry["overloads"]}, {"CFrame"})

    def test_value_types_only_include_types_declared_as_globals(self):
        source = """declare extern type CFrame with end
declare CFrame: {new: () -> CFrame}
declare extern type Part with end
declare Classes: {define: (name: string) -> ()}
"""

        self.assertEqual(collect_value_types([source]), ["CFrame"])

    def test_exported_type_alias_tables_are_indexed(self):
        members = {}
        source = """export type RuntimeRenderer = {
    Width: number,
    Pool: {new: (callback: () -> ()) -> number},
}
"""

        add_declared_table_members(source, members)

        properties = {entry["name"]: entry for entry in members["RuntimeRenderer"]["properties"]}
        self.assertIn("Width", properties)
        self.assertEqual(properties["Pool"]["type"], "{new: (callback: () -> ()) -> number}")

    def test_function_type_aliases_are_exposed_as_methods(self):
        members = {}
        source = """export type RuntimeFunction = (...any) -> ...any
export type RuntimeLibrary = {Run: RuntimeFunction}
"""

        add_declared_table_members(source, members)

        methods = {entry["name"]: entry for entry in members["RuntimeLibrary"]["methods"]}
        self.assertIn("Run", methods)
        self.assertEqual(methods["Run"]["returns"], "...any")

    def test_global_variable_types_are_collected_for_member_completion(self):
        source = """export type RuntimeRenderer = {Width: number}
declare renderer: RuntimeRenderer
declare task: TaskLibrary
"""

        self.assertEqual(
            collect_global_types(source),
            {"renderer": "RuntimeRenderer", "task": "TaskLibrary"},
        )

    def test_global_function_signatures_are_available_for_help(self):
        functions = collect_global_functions([
            """declare function gcinfo(): number
@checked declare function setfenv<T..., R...>(target: number | (T...) -> R..., env: {[string]: any}): ((T...) -> R...)?
"""
        ])

        self.assertEqual(functions["gcinfo"]["returns"], "number")
        self.assertEqual(functions["setfenv"]["parameters"][0], "target: number | (T...) -> R...")
        self.assertIn("env: {[string]: any}", functions["setfenv"]["parameters"])


if __name__ == "__main__":
    unittest.main()
