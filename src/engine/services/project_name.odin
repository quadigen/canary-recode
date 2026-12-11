package services

Project_Name_Validation_Error :: proc(name: string) -> (string, bool) {
	if len(name) == 0 {
		return "Please enter a project name.", false
	}
	if name == "." || name == ".." {
		return "The project name cannot be \".\" or \"..\".", false
	}
	has_non_whitespace := false
	for c in name {
		switch c {
		case '/', '\\', ':', '*', '?', '"', '<', '>', '|':
			return "The project name cannot contain / \\ : * ? \" < > or |.", false
		}
		if c != ' ' && c != '\t' {
			has_non_whitespace = true
		}
	}
	if !has_non_whitespace {
		return "The project name cannot be only spaces.", false
	}
	last := name[len(name) - 1]
	if last == ' ' || last == '.' {
		return "The project name cannot end with a space or a dot.", false
	}
	return "", true
}
