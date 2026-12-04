Console.WriteLine($"runtime {System.Runtime.InteropServices.RuntimeInformation.FrameworkDescription}");
Console.WriteLine($"Loop MethodImplementationFlags: {typeof(Svc).GetMethod(nameof(Svc.Loop))!.MethodImplementationFlags}");
Svc.Loop("call 1", 30);
Svc.Loop("call 2", 1);
Console.WriteLine("main end");

static class Svc
{
	public static void Loop(string call, int ticks)
	{
		for (var tick = 0; tick < ticks; tick++)
		{
			Thread.Sleep(1000);
			Console.WriteLine($"{call} tick {tick}: ORIGINAL");
		}
	}
}
