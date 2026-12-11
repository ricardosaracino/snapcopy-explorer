using SnapCopy;

var original = new InvalidOperationException("The selected file is unavailable.");
string reported = null;
var fallbackCalls = 0;
ActivationError.Report(original, message => reported = message, _ => fallbackCalls++);
Check(reported == original.Message && fallbackCalls == 0,
    "A working share host receives the original error without replacing the app window.");

reported = null;
ActivationError.Report(original, null, message => reported = message);
Check(reported == original.Message, "Direct Explorer activation displays the original error in the app.");

reported = null;
ActivationError.Report(original, _ => throw new InvalidOperationException("Share host closed."),
    message => reported = message);
Check(reported == original.Message, "A closed share host falls back to the app window.");

fallbackCalls = 0;
ActivationError.Report(original, _ => throw new InvalidOperationException("Share host closed."), _ =>
{
    fallbackCalls++;
    throw new InvalidOperationException("App window closed.");
});
Check(fallbackCalls == 1, "Failure of both reporting surfaces cannot escape the activation handler.");

fallbackCalls = 0;
ActivationError.Report(original, null, _ =>
{
    fallbackCalls++;
    throw new InvalidOperationException("App window closed.");
});
Check(fallbackCalls == 1, "Closing a directly activated window cannot cause a reporting exception.");

static void Check(bool condition, string message)
{
    if (!condition) throw new Exception(message);
    Console.WriteLine("PASS: " + message);
}
