using System.Collections;
using System.Collections.Concurrent;
using System.Globalization;
using System.Runtime.CompilerServices;
using System.Runtime.InteropServices;
using System.Text;

namespace Kinemium;

internal sealed unsafe class CallFrame
{
    private const int MaxValues = 201;
    private const int TextCapacity = 16 * 1024;

    [ThreadStatic] private static Stack<CallFrame>? pool;

    private readonly Variant* values = (Variant*)NativeMemory.AllocZeroed(MaxValues, (nuint)sizeof(Variant));
    private readonly byte* text = (byte*)NativeMemory.Alloc(TextCapacity);
    private readonly List<nint> large = [];
    private readonly List<int> owned = [];
    private int textUsed;
    private int count;

    internal int Count => count;
    internal Variant* this[int index] => values + index;

    internal static CallFrame Rent() => (pool ??= new()).TryPop(out CallFrame? frame) ? frame : new();

    internal void Return()
    {
        foreach (int index in owned) Native.Kinemium_VariantRelease(Native.Context, values + index);
        foreach (nint pointer in large) NativeMemory.Free((void*)pointer);
        owned.Clear();
        large.Clear();
        new Span<Variant>(values, count).Clear();
        textUsed = 0;
        count = 0;
        pool!.Push(this);
    }

    internal Variant* Add(object? value)
    {
        Variant* output = Reserve();
        Write(output, value);
        return output;
    }

    internal Variant* AddText(string value)
    {
        Variant* output = Reserve();
        WriteText(output, value);
        return output;
    }

    internal Variant* Reserve()
    {
        if (count == MaxValues) throw new KinemiumException("Too many values in one call; the limit is 200.");
        return values + count++;
    }

    private byte* Allocate(int size)
    {
        if (size <= TextCapacity - textUsed)
        {
            byte* pointer = text + textUsed;
            textUsed += size;
            return pointer;
        }
        void* separate = NativeMemory.Alloc((nuint)size);
        large.Add((nint)separate);
        return (byte*)separate;
    }

    internal byte* Text(string value)
    {
        int size = Encoding.UTF8.GetMaxByteCount(value.Length) + 1;
        byte* pointer = Allocate(size);
        int written = Encoding.UTF8.GetBytes(value, new Span<byte>(pointer, size - 1));
        pointer[written] = 0;
        return pointer;
    }

    private void WriteText(Variant* output, string value)
    {
        int size = Encoding.UTF8.GetMaxByteCount(value.Length) + 1;
        byte* pointer = Allocate(size);
        output->Kind = VariantKind.String;
        output->TextLength = (ulong)Encoding.UTF8.GetBytes(value, new Span<byte>(pointer, size - 1));
        output->Text = pointer;
    }

    private void WriteOwned(Variant* output)
    {
        owned.Add((int)(output - values));
    }

    private void Write(Variant* output, object? value)
    {
        double* c = output->Components;
        switch (value)
        {
            case null: output->Kind = VariantKind.Nil; break;
            case string v: WriteText(output, v); break;
            case bool v: output->Kind = VariantKind.Boolean; output->Boolean = v ? (byte)1 : (byte)0; break;
            case double v: output->Kind = VariantKind.Number; output->Number = v; break;
            case int v: output->Kind = VariantKind.Number; output->Number = v; break;
            case float v: output->Kind = VariantKind.Number; output->Number = v; break;
            case long or uint or ulong or short or ushort or byte or sbyte or decimal or Half:
                output->Kind = VariantKind.Number;
                output->Number = Convert.ToDouble(value is Half half ? (double)half : value, CultureInfo.InvariantCulture);
                break;
            case char v: WriteText(output, v.ToString()); break;
            case Instance v: output->Kind = VariantKind.Instance; output->Instance = v.HandleValue; break;
            case LuaObject v: v.WriteTo(output); break;
            case ImageSource v: Write(output, v.Value); break;
            case Vector3 v: output->Kind = VariantKind.Vector3; (c[0], c[1], c[2]) = (v.X, v.Y, v.Z); break;
            case Vector2 v: output->Kind = VariantKind.Vector2; (c[0], c[1]) = (v.X, v.Y); break;
            case Color3 v: output->Kind = VariantKind.Color3; (c[0], c[1], c[2]) = (v.R, v.G, v.B); break;
            case UDim v: output->Kind = VariantKind.UDim; (c[0], c[1]) = (v.Scale, v.Offset); break;
            case UDim2 v:
                output->Kind = VariantKind.UDim2;
                (c[0], c[1], c[2], c[3]) = (v.X.Scale, v.X.Offset, v.Y.Scale, v.Y.Offset);
                break;
            case NumberRange v: output->Kind = VariantKind.NumberRange; (c[0], c[1]) = (v.Min, v.Max); break;
            case Rect v:
                output->Kind = VariantKind.Rect;
                (c[0], c[1], c[2], c[3]) = (v.Min.X, v.Min.Y, v.Max.X, v.Max.Y);
                break;
            case CFrame v: output->Kind = VariantKind.CFrame; v.CopyTo(new Span<double>(c, 12)); break;
            case byte[] v:
                output->Kind = VariantKind.Buffer;
                output->TextLength = (ulong)v.Length;
                output->Text = Allocate(Math.Max(v.Length, 1));
                v.CopyTo(new Span<byte>(output->Text, v.Length));
                break;
            case System.Enum v: WriteEnum(output, v); break;
            case Delegate v:
                CallbackTarget.Create(v, output);
                WriteOwned(output);
                break;
            case Task: throw new KinemiumException("A Task can't be passed to the engine. Await it first.");
            case IDictionary v:
                NewTable(output);
                foreach (DictionaryEntry entry in v) SetEntry(output, entry.Key, entry.Value);
                break;
            case ITuple v:
                NewTable(output);
                for (int index = 0; index < v.Length; index++) SetEntry(output, (double)(index + 1), v[index]);
                break;
            case IEnumerable v:
                NewTable(output);
                double position = 0;
                foreach (object? item in v) SetEntry(output, ++position, item);
                break;
            default:
                throw new KinemiumException(
                    $"{value.GetType()} can't be passed to the engine. Use numbers, text, engine types, lists, dictionaries or functions.");
        }
    }

    private void NewTable(Variant* output)
    {
        if (Native.Kinemium_VariantNewTable(Native.Checked(), output) == 0) throw new KinemiumException(Native.LastError());
        WriteOwned(output);
    }

    private static void SetEntry(Variant* table, object key, object? value)
    {
        CallFrame frame = Rent();
        try
        {
            if (Native.Kinemium_VariantSet(Native.Checked(), table, frame.Add(key), frame.Add(value)) == 0)
            {
                throw new KinemiumException(Native.LastError());
            }
        }
        finally { frame.Return(); }
    }

    private static readonly ConcurrentDictionary<Type, nint> enumNames = new();

    private static void WriteEnum(Variant* output, System.Enum value)
    {
        Type type = value.GetType();
        if (type.DeclaringType != typeof(Kinemium.Enum))
        {
            output->Kind = VariantKind.Number;
            output->Number = Convert.ToDouble(value, CultureInfo.InvariantCulture);
            return;
        }
        output->Kind = VariantKind.EnumItem;
        output->Integer = Convert.ToInt64(value, CultureInfo.InvariantCulture);
        output->TypeName = (byte*)enumNames.GetOrAdd(type, static type => Marshal.StringToCoTaskMemUTF8(type.Name));
    }
}

internal static unsafe class Values
{
    private static readonly Dictionary<nint, string> typeNames = [];

    internal static string TypeName(byte* pointer)
    {
        if (pointer == null) return "";
        if (!typeNames.TryGetValue((nint)pointer, out string? name))
        {
            name = Marshal.PtrToStringUTF8((nint)pointer)!;
            typeNames[(nint)pointer] = name;
        }
        return name;
    }

    internal static void Reset() => typeNames.Clear();

    internal static object? ToObject(Variant* value, bool borrowed)
    {
        double* c = value->Components;
        switch (value->Kind)
        {
            case VariantKind.Nil: return null;
            case VariantKind.Boolean: return value->Boolean != 0;
            case VariantKind.Number: return value->Number;
            case VariantKind.Integer: return value->Integer;
            case VariantKind.String: return Encoding.UTF8.GetString(value->Text, (int)value->TextLength);
            case VariantKind.Buffer: return new ReadOnlySpan<byte>(value->Text, (int)value->TextLength).ToArray();
            case VariantKind.Vector3: return new Vector3(c[0], c[1], c[2]);
            case VariantKind.Vector2: return new Vector2(c[0], c[1]);
            case VariantKind.Color3: return new Color3(c[0], c[1], c[2]);
            case VariantKind.UDim: return new UDim(c[0], c[1]);
            case VariantKind.UDim2: return new UDim2(c[0], c[1], c[2], c[3]);
            case VariantKind.NumberRange: return new NumberRange(c[0], c[1]);
            case VariantKind.Rect: return new Rect(c[0], c[1], c[2], c[3]);
            case VariantKind.CFrame: return new CFrame(new ReadOnlySpan<double>(c, 12));
            case VariantKind.Instance: return Instance.Wrap(value->Instance);
            case VariantKind.EnumItem:
                Type? type = typeof(Kinemium.Enum).GetNestedType(TypeName(value->TypeName));
                return type != null
                    ? System.Enum.ToObject(type, value->Integer)
                    : Encoding.UTF8.GetString(value->Text, (int)value->TextLength);
        }
        Variant copy = *value;
        if (borrowed && Native.Kinemium_VariantCopy(Native.Checked(), value, &copy) == 0)
        {
            throw new KinemiumException(Native.LastError());
        }
        LuaReference reference = new(copy.Kind, copy.Reference);
        value->Reference = borrowed ? value->Reference : 0;
        return copy.Kind switch
        {
            VariantKind.Table => new LuaTable(reference),
            VariantKind.Function => new LuaFunction(reference),
            VariantKind.Signal => new Signal(reference),
            VariantKind.Datatype => LuaObject.Datatype(TypeName(copy.TypeName), reference),
            _ => new LuaObject(reference),
        };
    }

    internal static T? To<T>(Variant* value, bool borrowed)
    {
        if (typeof(T) == typeof(double) && value->Kind == VariantKind.Number)
        {
            double number = value->Number;
            return Unsafe.As<double, T>(ref number);
        }
        if (typeof(T) == typeof(bool) && value->Kind == VariantKind.Boolean)
        {
            bool flag = value->Boolean != 0;
            return Unsafe.As<bool, T>(ref flag);
        }
        if (typeof(T) == typeof(Vector3) && value->Kind == VariantKind.Vector3)
        {
            Vector3 vector = new(value->Components[0], value->Components[1], value->Components[2]);
            return Unsafe.As<Vector3, T>(ref vector);
        }
        if (typeof(T) == typeof(CFrame) && value->Kind == VariantKind.CFrame)
        {
            CFrame frame = new(new ReadOnlySpan<double>(value->Components, 12));
            return Unsafe.As<CFrame, T>(ref frame);
        }
        object? boxed = ToObject(value, borrowed);
        return boxed is T typed ? typed : (T?)Change(boxed, typeof(T));
    }

    internal static object? Change(object? value, Type type)
    {
        Type target = Nullable.GetUnderlyingType(type) ?? type;
        if (value == null) return type.IsValueType && target == type ? Activator.CreateInstance(type) : null;
        if (target.IsInstanceOfType(value)) return value;
        if (value is double or long)
        {
            if (target.IsEnum) return System.Enum.ToObject(target, Convert.ToInt64(value, CultureInfo.InvariantCulture));
            if (target.IsPrimitive || target == typeof(decimal))
            {
                if (value is double fraction && target != typeof(float) && target != typeof(decimal)) value = Math.Truncate(fraction);
                return Convert.ChangeType(value, target, CultureInfo.InvariantCulture);
            }
        }
        if (target == typeof(ImageSource) && ImageSource.From(value) is { } image) return image;
        if (value is string name && target.IsEnum && System.Enum.TryParse(target, name, out object? item)) return item;
        if (value is LuaTable table)
        {
            if (target.IsArray)
            {
                Type element = target.GetElementType()!;
                int length = table.Length;
                Array array = Array.CreateInstance(element, length);
                for (int index = 0; index < length; index++) array.SetValue(Change(table[index + 1], element), index);
                return array;
            }
            if (target.IsGenericType && target.GetGenericTypeDefinition() == typeof(List<>))
            {
                Type element = target.GetGenericArguments()[0];
                IList list = (IList)Activator.CreateInstance(target)!;
                for (int index = 1; index <= table.Length; index++) list.Add(Change(table[index], element));
                return list;
            }
            if (target.IsGenericType && target.GetGenericTypeDefinition() == typeof(Dictionary<,>))
            {
                Type[] arguments = target.GetGenericArguments();
                IDictionary dictionary = (IDictionary)Activator.CreateInstance(target)!;
                foreach ((object key, object? item2) in table) dictionary.Add(Change(key, arguments[0])!, Change(item2, arguments[1]));
                return dictionary;
            }
        }
        throw new InvalidCastException($"Expected {Describe(target)}, got {Describe(value.GetType())}.");
    }

    private static string Describe(Type type) => type.Name switch
    {
        "Double" or "Int64" or "Int32" or "Single" => "a number",
        "String" => "text",
        "Boolean" => "true or false",
        "LuaTable" => "a table",
        "LuaFunction" => "a function",
        _ => type.Name,
    };
}
