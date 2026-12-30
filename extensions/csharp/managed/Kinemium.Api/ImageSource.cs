namespace Kinemium;

/// <summary>An image given as a URI or as an Image instance, such as an EditableImage.</summary>
public sealed record ImageSource
{
    private ImageSource(object value) => Value = value;

    internal object Value { get; }

    /// <summary>The URI, or null when this is an Image instance.</summary>
    public string? Uri => Value as string;
    /// <summary>The Image instance, or null when this is a URI.</summary>
    public Image? Instance => Value as Image;

    public static implicit operator ImageSource(string uri) => new((object)uri);
    public static implicit operator ImageSource(Image image) => new((object)image);

    internal static ImageSource? From(object value) => value is string or Image ? new(value) : null;

    public override string ToString() => Value.ToString() ?? "";
}
