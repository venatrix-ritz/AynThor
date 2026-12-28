using System; using System.IO; using System.Linq; using System.Reflection; using Mono.Cecil; using Mono.Cecil.Cil;
static class P {
  const string Dir = "/storage/emulated/0/ONICompanion";
  static int Main(string[] a) {
    if (a[0] == "test") return Test(a[1], a[2]);
    var m = ModuleDefinition.ReadModule(a[0]);
    var t = m.GetType("OniCompanionLink.LocalMode");
    if (a[1] == "dump") { foreach (var x in t.Methods) { Console.WriteLine(x.FullName); if (x.Name == "FindCompanionDir" && x.Parameters.Count == 1) foreach (var i in x.Body.Instructions) Console.WriteLine("  " + i); } Console.WriteLine(string.Join(", ", m.AssemblyReferences.Select(r => r.Name + " " + r.Version))); return 0; }
    var f = t.Methods.Single(x => x.Name == "FindCompanionDir" && x.Parameters.Count == 1);
    var valid = t.Methods.Single(x => x.Name == "ValidMarker");
    var refs = m.Types.SelectMany(x => x.NestedTypes.Append(x)).SelectMany(x => x.Methods).Where(x => x.HasBody).SelectMany(x => x.Body.Instructions).Select(i => i.Operand).OfType<MethodReference>().ToList();
    var exists = refs.First(r => r.FullName == "System.Boolean System.IO.File::Exists(System.String)");
    var read = refs.First(r => r.FullName == "System.String System.IO.File::ReadAllText(System.String,System.Text.Encoding)");
    var read1 = new MethodReference("ReadAllText", m.TypeSystem.String, read.DeclaringType); read1.Parameters.Add(new ParameterDefinition(m.TypeSystem.String));
    var ctor = f.Body.Instructions.Select(i => i.Operand).OfType<MethodReference>().First(r => r.Name == ".ctor" && r.DeclaringType.FullName == "System.Func`2<System.String,System.String>");
    var il = f.Body.GetILProcessor(); var first = f.Body.Instructions[0];
    void E(Instruction i) => il.InsertBefore(first, i);
    E(il.Create(OpCodes.Ldstr, Dir + "/marker.json")); E(il.Create(OpCodes.Call, exists)); E(il.Create(OpCodes.Brfalse, first));
    E(il.Create(OpCodes.Ldnull)); E(il.Create(OpCodes.Ldftn, read1)); E(il.Create(OpCodes.Newobj, ctor)); E(il.Create(OpCodes.Ldstr, Dir + "/marker.json"));
    E(il.Create(OpCodes.Call, valid)); E(il.Create(OpCodes.Brtrue, first));
    E(il.Create(OpCodes.Ldarg_0)); E(il.Create(OpCodes.Ldstr, "marker in Android shared storage")); E(il.Create(OpCodes.Stind_Ref));
    E(il.Create(OpCodes.Ldstr, Dir + "/companion")); E(il.Create(OpCodes.Ret));
    f.Body.MaxStackSize = Math.Max(f.Body.MaxStackSize, 8);
    m.Write(a[1]); Console.WriteLine("written " + a[1]); return 0;
  }
  // Run with the current drive holding a fake /storage/emulated/0.
  static int Test(string dll, string root) {
    AppDomain.CurrentDomain.AssemblyResolve += (s, e) => e.Name.StartsWith("Newtonsoft.Json") ? typeof(Newtonsoft.Json.Linq.JObject).Assembly : null;
    var f = Assembly.LoadFrom(dll).GetType("OniCompanionLink.LocalMode").GetMethods(BindingFlags.Public | BindingFlags.Static).Single(x => x.Name == "FindCompanionDir" && x.GetParameters().Length == 1);
    string marker = Path.Combine(root, "storage/emulated/0/ONICompanion/marker.json"); int bad = 0;
    void C(string what, string text, string want) { if (text == null) File.Delete(marker); else File.WriteAllText(marker, text); var p = new object[] { null }; var r = (string)f.Invoke(null, p); bool ok = r == want; if (!ok) bad++; Console.WriteLine((ok ? "ok   " : "FAIL ") + what + " -> " + (r ?? "null") + " (" + p[0] + ")"); }
    Directory.CreateDirectory(Path.GetDirectoryName(marker));
    C("no marker", null, null);
    C("good marker", "{\"schema\":1,\"app\":\"oni-companion\",\"createdAt\":\"2026-12-28T00:00:00Z\",\"appVersion\":\"1.4.0\",\"emulator\":\"OxyDroid\"}", Dir + "/companion");
    C("other app's marker", "{\"schema\":1,\"app\":\"other\"}", null);
    C("broken marker", "garbage", null);
    return bad;
  }
}
