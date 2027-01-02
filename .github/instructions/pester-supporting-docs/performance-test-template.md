# Performance Test Template

Use this template to measure performance and to find a regression. TST-43 requires performance tests
for a function that processes more than 100 items. These tests check timing and memory use. The
baseline file and the requirement give the limits. The figures below are placeholders.

The rules are in the [Pester rules](../powershell-pester.instructions.md). The file below passes on
Pester 6.3.0 under PowerShell 7.6, PowerShell 7.7, and Windows PowerShell 5.1.

Do not use emoji in generated code, documentation, or test output. Use plain text and standard
ASCII characters only (STY-06, TST-07).

## The Code Under Test

The template tests the module `ModuleName` from the [unit test template](./unit-test-template.md).
`Get-ThingSummary -Thing <object[]>` reads each thing once and returns one object for each state,
with the number of things in that state.

## The Baseline File

A data file has the limits that change when the code changes. A new baseline is thus a change to
data and not to the tests. When the file, or a figure in it, is missing, a test uses a default.

```powershell
# Tests/TestData/Baselines/performance-baselines.psd1
@{
    BaselineInputMilliseconds = 1000
}
```

A `.psd1` file contains only literals. Thus write a duration as a number of milliseconds, not as a
`[timespan]`.

## The Test File

```powershell
#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '6.3.0' }

#pester:no-parallel
#pester:no-shuffle

BeforeAll {
    $moduleRoot = Split-Path -Path $PSScriptRoot -Parent
    $modulePath = Join-Path -Path $moduleRoot -ChildPath 'ModuleName.psd1'
    $loadedCopies = @(Get-Module -Name ModuleName)
    if ($loadedCopies.Count -ne 1 -or $loadedCopies[0].ModuleBase -ne $moduleRoot) {
        # The copy in this folder is the code under test, and it has to be the only one loaded.
        $loadedCopies | Remove-Module -Force
        Import-Module -Name $modulePath
    }

    # Performance test configuration
    $performanceConfig = @{
        BaselineDataSize = 2000
        ScaleTestDataSize = 20000
        MaxExecutionTime = [timespan]::FromSeconds(5)
        MaxMemoryUsageMB = 100
        WarmupIterations = 3
        WarmupSeconds = 4
        TestIterations = 5
    }

    # Load the performance baselines. Without the file, each test falls back to its default.
    $dataPath = Join-Path -Path $PSScriptRoot -ChildPath 'TestData'
    $baselineFolder = Join-Path -Path $dataPath -ChildPath 'Baselines'
    $baselinePath = Join-Path -Path $baselineFolder -ChildPath 'performance-baselines.psd1'
    if (Test-Path -LiteralPath $baselinePath) {
        $performanceBaselines = Import-PowerShellDataFile -LiteralPath $baselinePath
    } else {
        $performanceBaselines = @{}
    }

    $largeInput = foreach ($index in 1..$performanceConfig.ScaleTestDataSize) {
        $state = if ($index % 3 -eq 0) { 'failed' } elseif ($index % 2 -eq 0) { 'stopped' } else { 'ready' }
        [PSCustomObject]@{ Name = "thing-$index"; State = $state }
    }
    $smallInput = $largeInput | Select-Object -First $performanceConfig.BaselineDataSize

    # The tests add their figures here, and AfterAll saves them.
    $performanceMetrics = @{}

    # The first call pays for module loading and compilation, so it is made before any measurement.
    $null = Get-ThingSummary -Thing $smallInput
}

AfterAll {
    # Save the performance metrics for comparison with later runs.
    $resultsPath = Join-Path -Path $PSScriptRoot -ChildPath 'Results'
    if (-not (Test-Path -LiteralPath $resultsPath)) {
        $null = New-Item -Path $resultsPath -ItemType Directory
    }

    $performanceMetrics.TestDate = (Get-Date).ToString('o')
    $performanceMetrics.PowerShellVersion = $PSVersionTable.PSVersion.ToString()
    $performanceMetrics.Platform = [System.Environment]::OSVersion.Platform.ToString()

    $fileName = 'performance-results-{0}.json' -f (Get-Date -Format 'yyyyMMdd-HHmmss')
    $json = ConvertTo-Json -InputObject $performanceMetrics -Depth 10
    Set-Content -LiteralPath (Join-Path -Path $resultsPath -ChildPath $fileName) -Value $json -Encoding ascii
}

Describe 'Get-ThingSummary performance' -Tag 'Performance', 'Benchmark' {
    Context 'Execution time baselines' {
        BeforeEach {
            # Warm up the function.
            foreach ($iteration in 1..$performanceConfig.WarmupIterations) {
                $null = Get-ThingSummary -Thing $smallInput
            }

            # Force garbage collection for a consistent baseline.
            [System.GC]::Collect()
            [System.GC]::WaitForPendingFinalizers()
        }

        It 'Should process the baseline input faster than the limit' {
            { Get-ThingSummary -Thing $smallInput } | Should-BeFasterThan '1s'
        }

        It 'Should stay within the baseline across iterations' {
            $baselineMs = 1000
            if ($performanceBaselines.ContainsKey('BaselineInputMilliseconds')) {
                $baselineMs = $performanceBaselines.BaselineInputMilliseconds
            }

            # Run several iterations for an accurate measurement.
            $measurements = foreach ($iteration in 1..$performanceConfig.TestIterations) {
                (Measure-Command { $null = Get-ThingSummary -Thing $smallInput }).TotalMilliseconds
            }
            $averageMs = ($measurements | Measure-Object -Average).Average
            $maximumMs = ($measurements | Measure-Object -Maximum).Maximum
            $performanceMetrics.AverageMilliseconds = $averageMs
            $performanceMetrics.MaximumMilliseconds = $maximumMs

            $averageMs | Should-BeLessThan $baselineMs
            $maximumMs | Should-BeLessThan ($baselineMs * 1.5) -Because 'the peak may exceed the baseline by half'
        }

        It 'Should scale efficiently with data volume' {
            $smallRuns = foreach ($iteration in 1..$performanceConfig.TestIterations) {
                (Measure-Command { $null = Get-ThingSummary -Thing $smallInput }).TotalMilliseconds
            }
            $largeRuns = foreach ($iteration in 1..$performanceConfig.TestIterations) {
                (Measure-Command { $null = Get-ThingSummary -Thing $largeInput }).TotalMilliseconds
            }
            $smallBest = ($smallRuns | Measure-Object -Minimum).Minimum
            $largeBest = ($largeRuns | Measure-Object -Minimum).Minimum

            # A floor of one millisecond keeps timer resolution from deciding the ratio.
            $dataScaleFactor = $performanceConfig.ScaleTestDataSize / $performanceConfig.BaselineDataSize
            $timeScaleFactor = $largeBest / [math]::Max($smallBest, 1)
            $scalingEfficiency = $timeScaleFactor / $dataScaleFactor
            $performanceMetrics.ScalingEfficiency = $scalingEfficiency

            $scalingEfficiency | Should-BeLessThan 1.5 -Because 'the summary reads each thing once'
        }

        It 'Should complete a large data set within the time limit' {
            $elapsed = Measure-Command {
                $result = @(Get-ThingSummary -Thing $largeInput)
            }

            $result | Should-BeCollection -Count 3
            ($result | Measure-Object -Property Count -Sum).Sum | Should-Be $performanceConfig.ScaleTestDataSize
            $elapsed.TotalMilliseconds | Should-BeLessThan $performanceConfig.MaxExecutionTime.TotalMilliseconds
        }

        It 'Should maintain consistent performance across iterations' {
            # .NET compiles code that runs often again while it runs, so the first calls are slower.
            # The warm-up lasts some seconds, because a few calls are not enough for that.
            $warmup = [System.Diagnostics.Stopwatch]::StartNew()
            while ($warmup.Elapsed.TotalSeconds -lt $performanceConfig.WarmupSeconds) {
                $null = Get-ThingSummary -Thing $largeInput
            }

            # One measurement repeats the call until it lasts at least a quarter of a second.
            $callCount = 1
            do {
                $callCount *= 2
                $elapsed = Measure-Command {
                    foreach ($call in 1..$callCount) {
                        $null = Get-ThingSummary -Thing $largeInput
                    }
                }
            } while ($elapsed.TotalMilliseconds -lt 250)
            $iterations = 10

            $measurements = foreach ($iteration in 1..$iterations) {
                [System.GC]::Collect()
                [System.GC]::WaitForPendingFinalizers()
                $elapsed = Measure-Command {
                    foreach ($call in 1..$callCount) {
                        $null = Get-ThingSummary -Thing $largeInput
                    }
                }
                $elapsed.TotalMilliseconds
            }

            # Coefficient of variation: the standard deviation as a share of the average.
            $average = ($measurements | Measure-Object -Average).Average
            $squares = foreach ($measurement in $measurements) {
                ($measurement - $average) * ($measurement - $average)
            }
            $standardDeviation = [math]::Sqrt(($squares | Measure-Object -Sum).Sum / $iterations)
            $variation = $standardDeviation / $average
            $performanceMetrics.CoefficientOfVariation = $variation

            $variation | Should-BeLessThan 0.20 -Because 'the time should be stable across runs'
        }
    }

    Context 'Memory usage' {
        It 'Should maintain a reasonable memory footprint' {
            $beforeMemory = [System.GC]::GetTotalMemory($true)

            $null = Get-ThingSummary -Thing $largeInput

            # No collection is forced here, so the figure includes what the call left behind.
            $afterMemory = [System.GC]::GetTotalMemory($false)
            $memoryUsedMB = ($afterMemory - $beforeMemory) / 1MB
            $performanceMetrics.MemoryUsedMB = $memoryUsedMB

            $memoryUsedMB | Should-BeLessThan $performanceConfig.MaxMemoryUsageMB
        }

        It 'Should release memory after completion' {
            $beforeMemory = [System.GC]::GetTotalMemory($true)

            $null = Get-ThingSummary -Thing $largeInput

            [System.GC]::Collect()
            [System.GC]::WaitForPendingFinalizers()
            [System.GC]::Collect()
            $afterMemory = [System.GC]::GetTotalMemory($true)
            $memoryDifferenceMB = [math]::Abs($afterMemory - $beforeMemory) / 1MB

            # Most of the memory must be released. The tolerance is 10 MB.
            $memoryDifferenceMB | Should-BeLessThan 10 -Because 'the function should not retain allocations'
        }

        It 'Should not have memory leaks with repeated calls' {
            $initialMemory = [System.GC]::GetTotalMemory($true)

            # Measure the memory after every fifth call.
            $memoryMeasurements = foreach ($call in 1..20) {
                $null = Get-ThingSummary -Thing $smallInput
                if ($call % 5 -eq 0) {
                    [System.GC]::Collect()
                    ([System.GC]::GetTotalMemory($true) - $initialMemory) / 1MB
                }
            }

            # Memory must not keep growing: at most 5 MB between the first and the last measurement.
            $memoryMeasurements | Should-BeCollection -Count 4
            $memoryGrowth = $memoryMeasurements[-1] - $memoryMeasurements[0]
            $memoryGrowth | Should-BeLessThan 5 -Because 'repeated calls must not leak'
        }
    }

    Context 'Throughput and scalability' {
        It 'Should achieve the minimum throughput' {
            # Things for each second
            $requiredThroughput = 50

            $elapsed = Measure-Command {
                $result = @(Get-ThingSummary -Thing $smallInput)
            }

            ($result | Measure-Object -Property Count -Sum).Sum | Should-Be $performanceConfig.BaselineDataSize
            $actualThroughput = $performanceConfig.BaselineDataSize / $elapsed.TotalSeconds
            $performanceMetrics.ThingsPerSecond = $actualThroughput
            $actualThroughput | Should-BeGreaterThan $requiredThroughput
        }

        It 'Should handle concurrent execution efficiently' {
            $thingCount = $performanceConfig.ScaleTestDataSize
            $jobScript = {
                param($ModulePath, $ThingCount, $WarmupSeconds)

                Import-Module -Name $ModulePath
                $things = foreach ($index in 1..$ThingCount) {
                    [PSCustomObject]@{ Name = "thing-$index"; State = 'ready' }
                }
                $warmup = [System.Diagnostics.Stopwatch]::StartNew()
                while ($warmup.Elapsed.TotalSeconds -lt $WarmupSeconds) {
                    $null = Get-ThingSummary -Thing $things
                }

                # The jobs do not start at the same moment. Two seconds of calls make them overlap.
                $window = [System.Diagnostics.Stopwatch]::StartNew()
                $runs = @(
                    while ($window.Elapsed.TotalSeconds -lt 2) {
                        (Measure-Command { $summary = @(Get-ThingSummary -Thing $things) }).TotalMilliseconds
                    }
                )

                # The median, because the best call is one that did not have to wait.
                $sortedRuns = @($runs | Sort-Object)
                [PSCustomObject]@{
                    ItemsProcessed = ($summary | Measure-Object -Property Count -Sum).Sum
                    MedianMilliseconds = $sortedRuns[[int][math]::Floor($sortedRuns.Count / 2)]
                }
            }

            # One job alone gives the time to compare with. A call in this session is no measure,
            # because the earlier tests already made the function faster here than in a new process.
            $jobArguments = $modulePath, $thingCount, $performanceConfig.WarmupSeconds
            $singleJob = Start-Job -ScriptBlock $jobScript -ArgumentList $jobArguments
            $singleResult = $singleJob | Wait-Job | Receive-Job
            $singleJob | Remove-Job

            $jobs = foreach ($jobNumber in 1..5) {
                Start-Job -ScriptBlock $jobScript -ArgumentList $jobArguments
            }
            $jobResults = @($jobs | Wait-Job | Receive-Job)
            $jobs | Remove-Job

            # Every job completed and processed every thing.
            $jobResults | Should-BeCollection -Count 5
            $jobResults | Should-All { $_.ItemsProcessed -eq $thingCount }
            $jobResults | Should-All { $_.MedianMilliseconds -lt 30000 }

            # A call in five jobs at once must not take more than three times as long as in one job.
            # With fewer than five processors the jobs share them, and the limit grows with that.
            $sharing = [math]::Max(1, 5 / [System.Environment]::ProcessorCount)
            $limitMs = [math]::Max($singleResult.MedianMilliseconds, 1) * 3 * $sharing
            $averageConcurrent = ($jobResults.MedianMilliseconds | Measure-Object -Average).Average
            $averageConcurrent | Should-BeLessThan $limitMs -Because 'the calls do not wait for each other'
        }
    }

    Context 'Resource utilization' {
        It 'Should use CPU resources efficiently' {
            $ownSample = $null
            if (Get-Command -Name Get-Counter -ErrorAction SilentlyContinue) {
                $processName = (Get-Process -Id $PID).ProcessName
                $idCounterPath = "\Process($processName*)\ID Process"
                $idCounter = Get-Counter -Counter $idCounterPath -ErrorAction SilentlyContinue
                if ($null -ne $idCounter) {
                    $ownSample = $idCounter.CounterSamples |
                        Where-Object { $_.CookedValue -eq $PID } |
                        Select-Object -First 1
                }
            }

            if ($null -eq $ownSample) {
                Set-ItResult -Skipped -Because 'CPU performance counters are not available'
            } else {
                $cpuCounter = $ownSample.Path -replace 'id process$', '% processor time'
                $before = (Get-Counter -Counter $cpuCounter).CounterSamples[0]

                foreach ($call in 1..10) {
                    $null = Get-ThingSummary -Thing $largeInput
                }

                $after = (Get-Counter -Counter $cpuCounter).CounterSamples[0]

                # The raw value counts processor time in the unit of the time stamp. 100 percent of
                # the result is every processor in use for the whole interval.
                $processorTime = $after.RawValue - $before.RawValue
                $interval = ($after.TimeStamp100nSec - $before.TimeStamp100nSec) * [Environment]::ProcessorCount
                $cpuUsage = 100 * $processorTime / $interval
                $performanceMetrics.ProcessorPercent = $cpuUsage

                $cpuUsage | Should-BeGreaterThan 0
                $cpuUsage | Should-BeLessThan 80
            }
        }

        It 'Should not create excessive temporary files' {
            $tempPath = [System.IO.Path]::GetTempPath()
            $startTime = Get-Date

            $null = Get-ThingSummary -Thing $largeInput

            $newFiles = @(
                Get-ChildItem -LiteralPath $tempPath -File | Where-Object { $_.CreationTime -ge $startTime }
            )

            # Other processes write to this folder too, so the limit is five files and not zero.
            $newFiles.Count | Should-BeLessThanOrEqual 5
        }
    }
}
```

## What The Template Shows

### A Time Limit

`Should-BeFasterThan` measures the piped script block and puts the measured time in the failure
message. Use it for a plain limit. Pipe the script block, not the result of it. Any input other than
a script block or a `[timespan]` is an error.

In these cases, use `Measure-Command`:

- The test needs the number itself, for a ratio, an average, or a coefficient of variation.
- The test must also assert the result of the measured call.

### Assertions Stay Outside The Measurement

An assertion inside `Measure-Command` adds its own time to the figure. The large-input test assigns
the result inside the measured script block, where the variable stays visible afterwards. It asserts
after the measurement. The assertion on the result also shows that the fast call did the work.

### Like Is Compared With Like

`Should-BeLessThan` cannot compare a `[timespan]` with a number. It fails with `Could not compare`:

```powershell
# Non-compliant: a TimeSpan compared with a number
$elapsed | Should-BeLessThan 5000

# Compliant: milliseconds compared with milliseconds
$elapsed.TotalMilliseconds | Should-BeLessThan 5000

# Compliant: a TimeSpan compared with a TimeSpan
$elapsed | Should-BeLessThan ([timespan]::FromSeconds(5))
```

### Measurements Are Made Stable

- `BeforeAll` builds the input once. The file makes one call before any measurement.
- The `BeforeEach` of the context `Execution time baselines` warms the function up again and forces
  a garbage collection. Every test of that context thus starts from the same state. The tests of
  the other contexts have no such block.
- The consistency test and the jobs of the concurrency test warm the function up for four seconds.
  .NET compiles code that runs often again while it runs. In new sessions of PowerShell 7, the calls
  were still becoming faster for 1 to 2.5 seconds.
- The baseline test runs several iterations and asserts the average and the maximum. The maximum can
  be at most half more than the baseline.
- The scaling test uses the best of several runs instead. The minimum is the better figure for a
  ratio, because a single run can include a garbage collection or another process that uses the
  processor.
- The limits are high enough for a slower computer. A limit close to the usual time makes the test
  fail at random, and people ignore a test that fails at random.

### Scaling

The scaling test divides the growth in time by the growth in data. For a function that reads each
item once, the result stays near 1. The values measured here were between 0.5 and 1.2. The limit of
1.5 permits this variation, and it fails a function whose time grows clearly faster than its input.

### Consistency

The consistency test computes the coefficient of variation over 10 iterations and requires less than
20 percent. A measurement of a few milliseconds varies more with the timer and the scheduler than
with the code. Each measurement thus repeats the call until it lasts at least a quarter of a second.
The test finds the number of calls by doubling it. A number that is computed from the time of one
early call is too small, because that call is slower than the later ones.

These results were measured here with this function:

- Measurements of about 10 milliseconds gave a variation between 0.13 and 0.33.
- Measurements of 250 milliseconds after the warm-up gave a variation between 0.02 and 0.10.

### Memory

Three tests cover memory: the footprint during a call, the release after it, and the growth over
repeated calls. `[System.GC]::GetTotalMemory($true)` collects before it reads, which gives the first
figure. The footprint test reads the second figure without a collection.

### Throughput And Concurrent Runs

The throughput test divides the number of items by the elapsed time and asserts the result of the
call as well.

The concurrency test runs one job alone, and then the same job five times at once. A job is a new
process, so the script block receives the module path as an argument and imports the module. The
test compares the time of a call in the five jobs with the time of a call in the one job. Both are
new processes with the same warm-up. A call outside a job is not such a measure, because the earlier
tests already made the function faster there.

Each job measures for two seconds, so that the jobs overlap, and returns the median. The best call
is one that did not have to wait, so it hides what the test looks for. These results were measured
here with 20 processors:

| Function | Time in five jobs divided by the time in one job |
| --- | --- |
| The function as described | 1.4 to 2.0 |
| A copy whose calls wait for one mutex | 3.5 to 4.8 |

The limit is 3. With fewer than five processors, the jobs share them, and the test raises the limit.
With two processors, the limit is 7.5, and the test then no longer finds calls that wait for each
other.

### Processor And Temporary Files

The processor test reads the `% Processor Time` counter of its own process before and after the
work. It computes the share from the raw values of the two samples. When `Get-Counter` or the
counter is not available, the test marks itself as skipped.

The test finds its own counter instance through the `ID Process` counter, because the name of the
instance does not contain the process ID. In a measurement, a filter on the ID in the name matched
no sample, and the test then compared nothing.

The share is of all processors together. A single-threaded call that keeps one processor busy thus
gives 100 divided by the number of processors. On the 20 processors of the computer that was
measured, it was 4 percent.

The temporary-file test counts the files that appeared in the temporary folder during the call.

### Metrics Are Saved And Compared

These tests add figures to `$performanceMetrics`:

| Test | Figure |
| --- | --- |
| `Should stay within the baseline across iterations` | `AverageMilliseconds`, `MaximumMilliseconds` |
| `Should scale efficiently with data volume` | `ScalingEfficiency` |
| `Should maintain consistent performance across iterations` | `CoefficientOfVariation` |
| `Should maintain a reasonable memory footprint` | `MemoryUsedMB` |
| `Should achieve the minimum throughput` | `ThingsPerSecond` |
| `Should use CPU resources efficiently` | `ProcessorPercent` |

The processor test saves no figure when it marks itself as skipped. The other tests save no figure.

The top-level `AfterAll` writes the figures to a JSON file in `Tests/Results`, one file for each
run. The saved files are the history that the regression guidelines below use.
`performance-baselines.psd1` contains the baseline that a test compares with.

A shared helper can also build the large input. See
[Test Data Management Guide](./test-data-guide.md#performance-test-data).

### The File Does Not Run In Parallel

While other test files use the processor, a measured time is not reliable. Put the comment
`#pester:no-parallel` at the top of every performance test file. When a run sets `Run.Parallel`, the
comment keeps the file in the main session, one file at a time. That option is experimental and off
by default.

As a second precaution, also keep `Run.Parallel = $false` in `PesterConfiguration.Performance.psd1`,
the settings file of the performance run. See
[Pester Configuration Guide](./pester-configuration.md#settings-for-each-environment).

### The Run Is Not Shuffled

A performance baseline depends on a fixed order. Do not enable `Run.Shuffle` for a run of
performance tests (TST-46). The runner script in
[Test Execution Guide](./test-execution.md#the-test-runner-script) shuffles every other run and
keeps the performance tests in their declared order.

Put the comment `#pester:no-shuffle` at the top of every performance test file as well. When a run
includes every test type, the runner shuffles it. The comment then keeps the blocks and tests of the
file in the order in which they are written. See
[Test Execution Guide](./test-execution.md#shuffled-test-order).

### Coverage Is Off

Do not enable code coverage in a run that measures time. Coverage instruments the code that the run
measures. Tag the `Describe` block with `Performance` and with the category, here `Benchmark`
(TST-04). Run these tests in their own job with `Filter.Tag`, without `CodeCoverage.Enabled`.

## Performance Test Guidelines

### Baseline Establishment

- Before a measurement, warm up the function.
- Run several iterations, so that the figure is accurate.
- Force a garbage collection, so that the figures are consistent.
- Set realistic performance targets.

### Memory Testing

- Measure the memory use while the code runs.
- Check that the code releases the memory when it ends.
- Test for memory leaks with repeated calls.
- Monitor garbage collection patterns.

### Scalability Testing

- Test with increasing data sizes.
- Measure throughput and response time.
- Test the performance of concurrent runs.
- Test the limits of the resource use.

### Regression Detection

- Compare the figures with the baselines of earlier runs.
- Track the trend of the performance over time.
- When the performance becomes much worse, send an alert.
- Maintain a database of performance metrics.

### Resource Monitoring

- Monitor the CPU use.
- Track the creation of temporary files.
- When the code uses the network, measure the network use.
- Check that the code releases its resources.
