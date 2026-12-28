classdef TestTurBID < matlab.unittest.TestCase
    %TESTTURBID Run from the project root with runtests('tests').
    % Select Core, Graphics or Parallel with the 'Tag' option.
    % SPDX-License-Identifier: GPL-3.0-only

    methods (TestClassSetup)
        function addProjectFolder(testCase)
            root = fileparts(fileparts(mfilename('fullpath')));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(root));
        end
    end

    methods (TestMethodSetup)
        function preserveRandomState(testCase)
            testCase.addTeardown(@rng,rng);
        end
    end

    methods (Test, TestTags = {'Core'})
        function modelAndReferenceFrames(testCase)
            checkModel(testCase.outputFolder());
        end

        function freeRotation(~)
            checkRotation();
        end

        function contactAndFriction(~)
            checkContact();
        end

        function rotorSurfaceLabels(~)
            checkRotorSurfaceIdentity();
        end

        function fragmentGeometry(~)
            checkFragmentDisplayGeometry();
        end

        function eventWorkbook(testCase)
            checkEventExport(testCase.outputFolder());
        end

        function bladeStatistics(testCase)
            checkObjectOutput(testCase.outputFolder(),false);
        end
    end

    methods (Test, TestTags = {'Graphics'})
        function renderedBladeStatistics(testCase)
            checkObjectOutput(testCase.outputFolder(),true);
        end

        function meshViewpoint(testCase)
            checkMeshCamera(testCase.exampleMesh(),testCase.outputFolder());
        end

        function typographyAndFigureSize(testCase)
            checkPlotStyle(testCase.outputFolder(),testCase.exampleMesh());
        end
    end

    methods (Test, TestTags = {'Parallel'})
        function compareSerialAndProcessPool(testCase)
            testCase.assumeTrue(~isempty(which('lhsdesign')) && license('test','Statistics_Toolbox'), ...
                'Batch sampling requires Statistics and Machine Learning Toolbox.');
            testCase.assumeTrue(~isempty(which('parpool')) && license('test','Distrib_Computing_Toolbox'), ...
                'The CPU test requires Parallel Computing Toolbox.');
            pool = gcp('nocreate');
            testCase.assumeTrue(isempty(pool) || (~isa(pool,'parallel.ThreadPool') && pool.NumWorkers>=2), ...
                'This test needs at least two process workers and preserves existing pools.');
            checkParallel(testCase.outputFolder());
        end
    end

    methods (Access = private)
        function folder = outputFolder(testCase)
            fixture = testCase.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture());
            folder = fixture.Folder;
        end

        function mesh = exampleMesh(~)
            [events,chamber] = syntheticBladeEvents();
            selected = events([events.bladeNo]==90);
            mesh = blade.buildBladeImpactMesh(selected,10,model_post_config(),chamber);
        end
    end
end
