Console.WriteLine($"runtime {System.Runtime.InteropServices.RuntimeInformation.FrameworkDescription}");
Console.WriteLine($"LoopAsync MethodImplementationFlags: {typeof(Svc).GetMethod(nameof(Svc.LoopAsync))!.MethodImplementationFlags}");
await Svc.LoopAsync("call 1", 30);
await Svc.LoopAsync("call 2", 1);
Console.WriteLine("main end");

static class Svc
{
	public static async Task LoopAsync(string call, int ticks)
	{
		for (var tick = 0; tick < ticks; tick++)
		{
			await Task.Delay(1000);
			Console.WriteLine($"{call} tick {tick}: ORIGINAL");
		}
	}
}
