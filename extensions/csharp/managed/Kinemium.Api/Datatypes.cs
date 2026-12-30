using System.Globalization;

namespace Kinemium;

internal static class Text
{
    internal static string Of(params double[] values) =>
        string.Join(", ", values.Select(value => value.ToString("0.######", CultureInfo.InvariantCulture)));
}

public readonly record struct Vector3(double X = 0, double Y = 0, double Z = 0)
{
    public static readonly Vector3 Zero = new(0, 0, 0);
    public static readonly Vector3 One = new(1, 1, 1);
    public static readonly Vector3 XAxis = new(1, 0, 0);
    public static readonly Vector3 YAxis = new(0, 1, 0);
    public static readonly Vector3 ZAxis = new(0, 0, 1);

    public double Magnitude => Math.Sqrt(X * X + Y * Y + Z * Z);
    public Vector3 Unit => Magnitude is > 0 and var length ? this / length : Zero;

    public Vector3 Abs() => new(Math.Abs(X), Math.Abs(Y), Math.Abs(Z));
    public Vector3 Ceil() => new(Math.Ceiling(X), Math.Ceiling(Y), Math.Ceiling(Z));
    public Vector3 Floor() => new(Math.Floor(X), Math.Floor(Y), Math.Floor(Z));
    public Vector3 Sign() => new(Math.Sign(X), Math.Sign(Y), Math.Sign(Z));
    public double Dot(Vector3 other) => X * other.X + Y * other.Y + Z * other.Z;
    public Vector3 Cross(Vector3 other) => new(Y * other.Z - Z * other.Y, Z * other.X - X * other.Z, X * other.Y - Y * other.X);
    public Vector3 Lerp(Vector3 goal, double alpha) => this + (goal - this) * alpha;
    public Vector3 Max(Vector3 other) => new(Math.Max(X, other.X), Math.Max(Y, other.Y), Math.Max(Z, other.Z));
    public Vector3 Min(Vector3 other) => new(Math.Min(X, other.X), Math.Min(Y, other.Y), Math.Min(Z, other.Z));
    public bool FuzzyEq(Vector3 other, double epsilon = 1e-5) => (this - other).Magnitude <= epsilon * Math.Max(1, Magnitude);

    public double Angle(Vector3 other, Vector3? axis = null)
    {
        Vector3 cross = Cross(other);
        double angle = Math.Atan2(cross.Magnitude, Dot(other));
        return axis is { } around && cross.Dot(around) < 0 ? -angle : angle;
    }

    public static Vector3 operator +(Vector3 a, Vector3 b) => new(a.X + b.X, a.Y + b.Y, a.Z + b.Z);
    public static Vector3 operator -(Vector3 a, Vector3 b) => new(a.X - b.X, a.Y - b.Y, a.Z - b.Z);
    public static Vector3 operator *(Vector3 a, Vector3 b) => new(a.X * b.X, a.Y * b.Y, a.Z * b.Z);
    public static Vector3 operator /(Vector3 a, Vector3 b) => new(a.X / b.X, a.Y / b.Y, a.Z / b.Z);
    public static Vector3 operator *(Vector3 a, double b) => new(a.X * b, a.Y * b, a.Z * b);
    public static Vector3 operator *(double a, Vector3 b) => b * a;
    public static Vector3 operator /(Vector3 a, double b) => new(a.X / b, a.Y / b, a.Z / b);
    public static Vector3 operator -(Vector3 a) => new(-a.X, -a.Y, -a.Z);
    public override string ToString() => Text.Of(X, Y, Z);
}

public readonly record struct Vector2(double X = 0, double Y = 0)
{
    public static readonly Vector2 Zero = new(0, 0);
    public static readonly Vector2 One = new(1, 1);
    public static readonly Vector2 XAxis = new(1, 0);
    public static readonly Vector2 YAxis = new(0, 1);

    public double Magnitude => Math.Sqrt(X * X + Y * Y);
    public Vector2 Unit => Magnitude is > 0 and var length ? this / length : Zero;

    public Vector2 Abs() => new(Math.Abs(X), Math.Abs(Y));
    public Vector2 Ceil() => new(Math.Ceiling(X), Math.Ceiling(Y));
    public Vector2 Floor() => new(Math.Floor(X), Math.Floor(Y));
    public Vector2 Sign() => new(Math.Sign(X), Math.Sign(Y));
    public double Dot(Vector2 other) => X * other.X + Y * other.Y;
    public double Cross(Vector2 other) => X * other.Y - Y * other.X;
    public Vector2 Lerp(Vector2 goal, double alpha) => this + (goal - this) * alpha;
    public Vector2 Max(Vector2 other) => new(Math.Max(X, other.X), Math.Max(Y, other.Y));
    public Vector2 Min(Vector2 other) => new(Math.Min(X, other.X), Math.Min(Y, other.Y));
    public bool FuzzyEq(Vector2 other, double epsilon = 1e-5) => (this - other).Magnitude <= epsilon * Math.Max(1, Magnitude);

    public double Angle(Vector2 other, bool signed = false)
    {
        double angle = Math.Atan2(Cross(other), Dot(other));
        return signed ? angle : Math.Abs(angle);
    }

    public static Vector2 operator +(Vector2 a, Vector2 b) => new(a.X + b.X, a.Y + b.Y);
    public static Vector2 operator -(Vector2 a, Vector2 b) => new(a.X - b.X, a.Y - b.Y);
    public static Vector2 operator *(Vector2 a, Vector2 b) => new(a.X * b.X, a.Y * b.Y);
    public static Vector2 operator /(Vector2 a, Vector2 b) => new(a.X / b.X, a.Y / b.Y);
    public static Vector2 operator *(Vector2 a, double b) => new(a.X * b, a.Y * b);
    public static Vector2 operator *(double a, Vector2 b) => b * a;
    public static Vector2 operator /(Vector2 a, double b) => new(a.X / b, a.Y / b);
    public static Vector2 operator -(Vector2 a) => new(-a.X, -a.Y);
    public override string ToString() => Text.Of(X, Y);
}

public readonly record struct Color3(double R = 0, double G = 0, double B = 0)
{
    public static readonly Color3 Black = new(0, 0, 0);
    public static readonly Color3 White = new(1, 1, 1);

    public static Color3 FromRGB(double red, double green, double blue) => new(red / 255, green / 255, blue / 255);

    public static Color3 FromHSV(double hue, double saturation, double value)
    {
        double sector = (hue - Math.Floor(hue)) * 6;
        double chroma = value * saturation;
        double second = chroma * (1 - Math.Abs(sector % 2 - 1));
        double low = value - chroma;
        (double r, double g, double b) = (int)sector switch
        {
            0 => (chroma, second, 0.0),
            1 => (second, chroma, 0.0),
            2 => (0.0, chroma, second),
            3 => (0.0, second, chroma),
            4 => (second, 0.0, chroma),
            _ => (chroma, 0.0, second),
        };
        return new(r + low, g + low, b + low);
    }

    public static Color3 FromHex(string hex)
    {
        string digits = hex.TrimStart('#');
        if (digits.Length == 3) digits = string.Concat(digits.Select(digit => new string(digit, 2)));
        if (digits.Length != 6 || !uint.TryParse(digits, NumberStyles.HexNumber, CultureInfo.InvariantCulture, out uint value))
        {
            throw new FormatException($"'{hex}' is not a hex color.");
        }
        return FromRGB(value >> 16, value >> 8 & 255, value & 255);
    }

    public (double Hue, double Saturation, double Value) ToHSV()
    {
        double high = Math.Max(R, Math.Max(G, B));
        double range = high - Math.Min(R, Math.Min(G, B));
        if (range <= 0) return (0, 0, high);
        double hue = high == R ? (G - B) / range : high == G ? 2 + (B - R) / range : 4 + (R - G) / range;
        return ((hue / 6 + 1) % 1, range / high, high);
    }

    public string ToHex()
    {
        static int Channel(double value) => (int)Math.Round(Math.Clamp(value, 0, 1) * 255);
        return $"{Channel(R):x2}{Channel(G):x2}{Channel(B):x2}";
    }

    public Color3 Lerp(Color3 goal, double alpha) => new(R + (goal.R - R) * alpha, G + (goal.G - G) * alpha, B + (goal.B - B) * alpha);
    public static Color3 operator +(Color3 a, Color3 b) => new(a.R + b.R, a.G + b.G, a.B + b.B);
    public static Color3 operator -(Color3 a, Color3 b) => new(a.R - b.R, a.G - b.G, a.B - b.B);
    public static Color3 operator *(Color3 a, Color3 b) => new(a.R * b.R, a.G * b.G, a.B * b.B);
    public static Color3 operator *(Color3 a, double b) => new(a.R * b, a.G * b, a.B * b);
    public static Color3 operator /(Color3 a, double b) => new(a.R / b, a.G / b, a.B / b);
    public override string ToString() => Text.Of(R, G, B);
}

public readonly record struct UDim(double Scale = 0, double Offset = 0)
{
    public static readonly UDim Zero = new(0, 0);
    public UDim Lerp(UDim goal, double alpha) => new(Scale + (goal.Scale - Scale) * alpha, Offset + (goal.Offset - Offset) * alpha);
    public static UDim operator +(UDim a, UDim b) => new(a.Scale + b.Scale, a.Offset + b.Offset);
    public static UDim operator -(UDim a, UDim b) => new(a.Scale - b.Scale, a.Offset - b.Offset);
    public override string ToString() => Text.Of(Scale, Offset);
}

public readonly record struct UDim2(UDim X, UDim Y)
{
    public static readonly UDim2 Zero = new(0, 0, 0, 0);
    public UDim2(double xScale, double xOffset, double yScale, double yOffset) : this(new(xScale, xOffset), new(yScale, yOffset)) { }
    public static UDim2 FromScale(double x, double y) => new(x, 0, y, 0);
    public static UDim2 FromOffset(double x, double y) => new(0, x, 0, y);
    public UDim Width => X;
    public UDim Height => Y;
    public UDim2 Lerp(UDim2 goal, double alpha) => new(X.Lerp(goal.X, alpha), Y.Lerp(goal.Y, alpha));
    public static UDim2 operator +(UDim2 a, UDim2 b) => new(a.X + b.X, a.Y + b.Y);
    public static UDim2 operator -(UDim2 a, UDim2 b) => new(a.X - b.X, a.Y - b.Y);
    public override string ToString() => $"{{{X}}}, {{{Y}}}";
}

public readonly record struct NumberRange(double Min, double Max)
{
    public NumberRange(double value) : this(value, value) { }
    public override string ToString() => Text.Of(Min, Max);
}

public readonly record struct Rect(Vector2 Min, Vector2 Max)
{
    public Rect(double minX, double minY, double maxX, double maxY) : this(new(minX, minY), new(maxX, maxY)) { }
    public double Width => Max.X - Min.X;
    public double Height => Max.Y - Min.Y;
    public override string ToString() => $"{Min}, {Max}";
}

/// <summary>A position and rotation.</summary>
public readonly struct CFrame : IEquatable<CFrame>
{
    private readonly Vector3 position, row0, row1, row2;
    private readonly bool rotated;

    private CFrame(Vector3 position, Vector3 row0, Vector3 row1, Vector3 row2) =>
        (this.position, this.row0, this.row1, this.row2, rotated) = (position, row0, row1, row2, true);

    internal CFrame(ReadOnlySpan<double> c) : this(new(c[0], c[1], c[2]), new(c[3], c[4], c[5]), new(c[6], c[7], c[8]), new(c[9], c[10], c[11])) { }

    public CFrame(double x, double y, double z) : this(new Vector3(x, y, z)) { }
    public CFrame(Vector3 position) : this(position, Vector3.XAxis, Vector3.YAxis, Vector3.ZAxis) { }
    public CFrame(Vector3 position, Vector3 lookAt) => this = LookAt(position, lookAt);

    public static readonly CFrame Identity = new(Vector3.Zero);

    private Vector3 Row0 => rotated ? row0 : Vector3.XAxis;
    private Vector3 Row1 => rotated ? row1 : Vector3.YAxis;
    private Vector3 Row2 => rotated ? row2 : Vector3.ZAxis;

    internal void CopyTo(Span<double> c)
    {
        (c[0], c[1], c[2]) = (position.X, position.Y, position.Z);
        (c[3], c[4], c[5]) = (Row0.X, Row0.Y, Row0.Z);
        (c[6], c[7], c[8]) = (Row1.X, Row1.Y, Row1.Z);
        (c[9], c[10], c[11]) = (Row2.X, Row2.Y, Row2.Z);
    }

    public Vector3 Position => position;
    public double X => position.X;
    public double Y => position.Y;
    public double Z => position.Z;
    public Vector3 RightVector => new(Row0.X, Row1.X, Row2.X);
    public Vector3 UpVector => new(Row0.Y, Row1.Y, Row2.Y);
    public Vector3 LookVector => new(-Row0.Z, -Row1.Z, -Row2.Z);
    public CFrame Rotation => new(Vector3.Zero, Row0, Row1, Row2);

    public static CFrame FromMatrix(Vector3 position, Vector3 right, Vector3 up, Vector3? back = null)
    {
        Vector3 z = back ?? right.Cross(up).Unit;
        return new(position, new(right.X, up.X, z.X), new(right.Y, up.Y, z.Y), new(right.Z, up.Z, z.Z));
    }

    public static CFrame FromAxisAngle(Vector3 axis, double angle)
    {
        Vector3 a = axis.Unit;
        (double s, double c) = Math.SinCos(angle);
        double t = 1 - c;
        return new(Vector3.Zero,
            new(t * a.X * a.X + c, t * a.X * a.Y - s * a.Z, t * a.X * a.Z + s * a.Y),
            new(t * a.X * a.Y + s * a.Z, t * a.Y * a.Y + c, t * a.Y * a.Z - s * a.X),
            new(t * a.X * a.Z - s * a.Y, t * a.Y * a.Z + s * a.X, t * a.Z * a.Z + c));
    }

    public static CFrame Angles(double x, double y, double z) =>
        FromAxisAngle(Vector3.XAxis, x) * FromAxisAngle(Vector3.YAxis, y) * FromAxisAngle(Vector3.ZAxis, z);

    public static CFrame FromEulerAnglesXYZ(double x, double y, double z) => Angles(x, y, z);

    public static CFrame FromEulerAnglesYXZ(double x, double y, double z) =>
        FromAxisAngle(Vector3.YAxis, y) * FromAxisAngle(Vector3.XAxis, x) * FromAxisAngle(Vector3.ZAxis, z);

    public static CFrame FromOrientation(double x, double y, double z) => FromEulerAnglesYXZ(x, y, z);

    public static CFrame LookAt(Vector3 at, Vector3 lookAt, Vector3? up = null) => LookAlong(at, lookAt - at, up);

    public static CFrame LookAlong(Vector3 at, Vector3 direction, Vector3? up = null)
    {
        Vector3 back = -direction.Unit;
        if (back == Vector3.Zero) return new(at);
        Vector3 right = (up ?? Vector3.YAxis).Cross(back);
        if (right.Magnitude < 1e-6) right = (Math.Abs(back.X) < 0.9 ? Vector3.XAxis : Vector3.ZAxis).Cross(back).Cross(back);
        right = right.Unit;
        return FromMatrix(at, right, back.Cross(right), back);
    }

    public Vector3 VectorToWorldSpace(Vector3 v) => new(Row0.Dot(v), Row1.Dot(v), Row2.Dot(v));
    public Vector3 VectorToObjectSpace(Vector3 v) => new(RightVector.Dot(v), UpVector.Dot(v), -LookVector.Dot(v));
    public Vector3 PointToWorldSpace(Vector3 v) => VectorToWorldSpace(v) + position;
    public Vector3 PointToObjectSpace(Vector3 v) => VectorToObjectSpace(v - position);
    public CFrame ToWorldSpace(CFrame other) => this * other;
    public CFrame ToObjectSpace(CFrame other) => Inverse() * other;

    public CFrame Inverse()
    {
        CFrame turned = new(Vector3.Zero, RightVector, UpVector, -LookVector);
        return new(turned.VectorToWorldSpace(-position), turned.row0, turned.row1, turned.row2);
    }

    public (Vector3 Axis, double Angle) ToAxisAngle()
    {
        double angle = Math.Acos(Math.Clamp((Row0.X + Row1.Y + Row2.Z - 1) / 2, -1, 1));
        if (angle < 1e-9) return (Vector3.XAxis, 0);
        if (Math.PI - angle > 1e-6) return (new Vector3(Row2.Y - Row1.Z, Row0.Z - Row2.X, Row1.X - Row0.Y).Unit, angle);
        Vector3 x = new((Row0.X + 1) / 2, Row0.Y / 2, Row0.Z / 2);
        Vector3 y = new(Row0.Y / 2, (Row1.Y + 1) / 2, Row1.Z / 2);
        Vector3 z = new(Row0.Z / 2, Row1.Z / 2, (Row2.Z + 1) / 2);
        Vector3 best = x.X >= y.Y && x.X >= z.Z ? x : y.Y >= z.Z ? y : z;
        return (best.Unit, angle);
    }

    public (double X, double Y, double Z) ToEulerAnglesXYZ() =>
        (Math.Atan2(-Row1.Z, Row2.Z), Math.Asin(Math.Clamp(Row0.Z, -1, 1)), Math.Atan2(-Row0.Y, Row0.X));

    public (double X, double Y, double Z) ToEulerAnglesYXZ() =>
        (Math.Asin(Math.Clamp(-Row1.Z, -1, 1)), Math.Atan2(Row0.Z, Row2.Z), Math.Atan2(Row1.X, Row1.Y));

    public (double X, double Y, double Z) ToOrientation() => ToEulerAnglesYXZ();

    public CFrame Lerp(CFrame goal, double alpha)
    {
        (Vector3 axis, double angle) = (Rotation.Inverse() * goal.Rotation).ToAxisAngle();
        return new CFrame(position.Lerp(goal.position, alpha)) * Rotation * FromAxisAngle(axis, angle * alpha);
    }

    public static CFrame operator *(CFrame a, CFrame b) => FromMatrix(
        a.PointToWorldSpace(b.position), a.VectorToWorldSpace(b.RightVector), a.VectorToWorldSpace(b.UpVector), a.VectorToWorldSpace(-b.LookVector));
    public static Vector3 operator *(CFrame a, Vector3 b) => a.PointToWorldSpace(b);
    public static CFrame operator +(CFrame a, Vector3 b) => new(a.position + b, a.Row0, a.Row1, a.Row2);
    public static CFrame operator -(CFrame a, Vector3 b) => a + -b;
    public static bool operator ==(CFrame a, CFrame b) => a.Equals(b);
    public static bool operator !=(CFrame a, CFrame b) => !a.Equals(b);
    public bool Equals(CFrame other) => position == other.position && Row0 == other.Row0 && Row1 == other.Row1 && Row2 == other.Row2;
    public override bool Equals(object? other) => other is CFrame frame && Equals(frame);
    public override int GetHashCode() => HashCode.Combine(position, Row0, Row1, Row2);
    public override string ToString() => Text.Of(X, Y, Z, Row0.X, Row0.Y, Row0.Z, Row1.X, Row1.Y, Row1.Z, Row2.X, Row2.Y, Row2.Z);
}
