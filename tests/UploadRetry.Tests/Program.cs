using SnapCopy;

int attempts = 0;
var error = await UploadRetry.RunAsync(attempt =>
{
    attempts++;
    if (attempt != 0) throw new Exception("Successful upload was retried.");
    return Task.CompletedTask;
});
Check(error == null && attempts == 1, "A successful file is uploaded only once.");

attempts = 0;
error = await UploadRetry.RunAsync(async attempt =>
{
    attempts++;
    await Task.Yield();
    if (attempt == 0) throw new IOException("Connection interrupted.");
});
Check(error == null && attempts == 2, "A transient failure gets exactly one retry.");

attempts = 0;
var finalError = new IOException("Still unavailable.");
error = await UploadRetry.RunAsync(async attempt =>
{
    attempts++;
    await Task.Yield();
    throw attempt == 0 ? new IOException("First failure.") : finalError;
});
Check(ReferenceEquals(error, finalError) && attempts == 2,
    "A permanent failure returns the final error after two attempts.");

attempts = 0;
error = await UploadRetry.RunAsync(attempt =>
{
    attempts++;
    throw new IOException("Cannot open file.");
});
Check(error is IOException && attempts == 2,
    "Synchronous file-open failures also obey the retry limit.");

var recovered = await UploadRetry.RunAsync(attempt => Task.CompletedTask);
Check(recovered == null, "A failed file does not prevent a subsequent upload.");

static void Check(bool condition, string message)
{
    if (!condition) throw new Exception(message);
    Console.WriteLine("PASS: " + message);
}
