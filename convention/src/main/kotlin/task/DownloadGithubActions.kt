package task

import extension.downloadRepository
import extension.getProperty
import org.gradle.api.DefaultTask
import org.gradle.api.GradleException
import org.gradle.api.Project
import org.gradle.api.tasks.TaskAction
import org.gradle.kotlin.dsl.register
import java.io.File
import java.net.URI

/**
 * Syncs the shared composite actions of `android-github-actions` into the host project's
 * `.github/actions/`, picking `actions/common` plus the folder of the project type set in the
 * `raxden.projectType` Gradle property. Nothing else under `.github/` is ever touched.
 */
open class DownloadGithubActions : DefaultTask() {

    @TaskAction
    fun execute() {
        downloadGithubActions()
    }

    private fun downloadGithubActions() {
        val projectType = readProjectType()
        val separator = "─".repeat(SEPARATOR_LENGTH)
        println()
        println("  ┌$separator")
        println("  │  Downloading Github Actions")
        println("  │  $GIT_GITHUB_ACTIONS_SOURCE")
        println("  │  Project type: ${projectType?.value ?: "not set"}")
        if (projectType == null) {
            logger.warn(
                "  │  WARNING: '$PROJECT_TYPE_PROPERTY' is not set, syncing the actions of every " +
                    "project type. Set it in gradle.properties to one of: ${ProjectType.validValues()}.",
            )
        }
        println("  ├$separator")

        val workDir = File(project.rootDir, WORK_DIR_NAME)
        val destination = File(project.rootDir, ACTIONS_DESTINATION)
        try {
            val source = URI.create(GIT_GITHUB_ACTIONS_SOURCE).toURL()
            val repository = project.downloadRepository(source, File(workDir, "repository"))
            val selection = selectActions(repository, projectType)
            val staged = stageActions(selection.actions, File(workDir, "actions"))
            replaceDirectory(staged, destination)

            println("  ├$separator")
            println("  │  Source folders: ${selection.sourceFolders.joinToString()}")
            println("  │  Actions written:")
            selection.actions.forEach { action -> println("  │    - ${action.name}") }
        } finally {
            workDir.deleteRecursively()
        }

        println("  ├$separator")
        println("  │  Saved to ${destination.absolutePath}")
        println("  └$separator")
        println()
    }

    private fun readProjectType(): ProjectType? {
        val value = project.rootProject.getProperty(PROJECT_TYPE_PROPERTY).trim()
        if (value.isEmpty()) return null
        return ProjectType.from(value) ?: throw GradleException(
            "Unknown $PROJECT_TYPE_PROPERTY '$value'. Valid values: ${ProjectType.validValues()}.",
        )
    }

    private fun selectActions(
        repository: File,
        projectType: ProjectType?,
    ): ActionsSelection {
        val sourceFolders = sourceFolders(repository, projectType)
        val actions = sourceFolders.flatMap { folder ->
            File(repository, folder).listFiles { file -> file.isDirectory }.orEmpty().sortedBy { it.name }
        }
        val duplicates = actions.groupBy { it.name }.filterValues { it.size > 1 }
        if (duplicates.isNotEmpty()) {
            val details = duplicates.entries.joinToString { (name, dirs) ->
                "'$name' in ${dirs.joinToString { it.parentFile.relativeTo(repository).path }}"
            }
            throw GradleException("Duplicated Github Actions, nothing was changed: $details.")
        }
        if (actions.isEmpty()) {
            throw GradleException(
                "No Github Actions found in ${sourceFolders.joinToString()}, nothing was changed.",
            )
        }
        return ActionsSelection(sourceFolders, actions)
    }

    private fun sourceFolders(
        repository: File,
        projectType: ProjectType?,
    ): List<String> {
        if (!File(repository, SHARED_ACTIONS_ROOT).isDirectory) {
            println("  │  No root '$SHARED_ACTIONS_ROOT/' folder found, using legacy '$LEGACY_ACTIONS_ROOT/'")
            return listOf(LEGACY_ACTIONS_ROOT)
        }
        val types = projectType?.let { listOf(it) } ?: ProjectType.entries
        return listOf("$SHARED_ACTIONS_ROOT/$COMMON_ACTIONS_FOLDER") +
            types.map { type -> "$SHARED_ACTIONS_ROOT/${type.value}" }
    }

    private fun stageActions(
        actions: List<File>,
        stagingDir: File,
    ): File {
        stagingDir.deleteRecursively()
        stagingDir.mkdirs()
        actions.forEach { action -> action.copyRecursively(File(stagingDir, action.name)) }
        return stagingDir
    }

    private fun replaceDirectory(
        source: File,
        destination: File,
    ) {
        destination.parentFile.mkdirs()
        if (!destination.deleteRecursively()) {
            throw GradleException("Could not delete ${destination.absolutePath}.")
        }
        if (!source.renameTo(destination)) {
            source.copyRecursively(destination, overwrite = true)
        }
    }

    private data class ActionsSelection(
        val sourceFolders: List<String>,
        val actions: List<File>,
    )

    private enum class ProjectType(
        val value: String,
    ) {
        APP("app"),
        LIBRARY("library"),
        ;

        companion object {

            fun from(
                value: String,
            ): ProjectType? = entries.firstOrNull { it.value == value }

            fun validValues(): String = entries.joinToString { it.value }
        }
    }

    companion object {

        const val TASK_NAME = "downloadGithubActions"
        private const val GROUP_TASK_NAME = "dependencies"
        private const val GIT_GITHUB_ACTIONS_SOURCE =
            "https://github.com/raxden/android-github-actions/archive/refs/heads/master.zip"
        private const val PROJECT_TYPE_PROPERTY = "raxden.projectType"
        private const val SHARED_ACTIONS_ROOT = "actions"
        private const val COMMON_ACTIONS_FOLDER = "common"
        private const val LEGACY_ACTIONS_ROOT = ".github/actions"
        private const val ACTIONS_DESTINATION = ".github/actions"
        private const val WORK_DIR_NAME = ".github_tmp"

        private const val SEPARATOR_LENGTH = 85

        fun register(
            project: Project,
        ) {
            project.tasks.register<DownloadGithubActions>(TASK_NAME) {
                group = GROUP_TASK_NAME
            }
        }
    }
}
